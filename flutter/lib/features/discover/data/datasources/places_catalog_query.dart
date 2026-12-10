part of 'places_local_store.dart';

extension _CatalogQuery on PlacesLocalStore {
  Future<List<Map<String, dynamic>>> _findPlaces(
    PlaceFilters filters, {
    required int skip,
    required int limit,
    required bool featured,
    required OutingVibe? legacyVibe,
    required bool Function() cancelled,
  }) async {
    final db = await open();
    if (db == null || cancelled()) return [];
    final query = filters.search.trim().isEmpty
        ? null
        : CatalogSearchQuery(
            filters.search,
            facetIndex: (await (_taxonomy ??= _readTaxonomy(db))).facetIndex,
          );
    if (cancelled()) return [];
    final prepared = _prepareCatalogQuery(
      filters,
      query,
      featured: featured,
      legacyVibe: legacyVibe,
    );
    final (:conditions, :rank, :distanceRank) = prepared;
    final lat = filters.latitude, lng = filters.longitude;
    final rankLat = filters.rankingLatitude ?? lat;
    final rankLng = filters.rankingLongitude ?? lng;
    final boundedLimit = limit < 0 ? 500 : limit.clamp(1, 500);
    final boundedSkip = math.max(0, skip);
    final from =
        'FROM catalog p LEFT JOIN catalog_index i ON i.place_row=p.rowid';

    if (query == null || !query.hasText) {
      final (sortFields, pageOrder) = filters.topRated
          ? (
              '$rank AS sort_value, i.rating_count AS rating_count',
              'sort_value DESC, rating_count DESC, place_id',
            )
          : rankLat != null && rankLng != null
          ? ('$distanceRank AS sort_value', 'sort_value DESC, place_id')
          : ('p.updated AS sort_value', 'sort_value DESC, place_id');
      final rows = await db.rawQuery(
        '''
        WITH page AS (
          SELECT p.rowid AS place_row, p.id AS place_id, $sortFields
          $from WHERE ${conditions.sql} ORDER BY $pageOrder LIMIT ? OFFSET ?
        )
        SELECT ${PlacesLocalStore._fields}
        FROM page CROSS JOIN catalog p ON p.rowid=page.place_row
        ORDER BY $pageOrder
        ''',
        [...conditions.args, boundedLimit, boundedSkip],
      );
      return cancelled() ? [] : _decodeDistances(rows, lat, lng);
    }

    const candidateLimit = 320;
    final candidateFields =
        'p.id, i.document, $rank AS rank_score, i.rating_count, $distanceRank AS distance_rank';
    final direct = await _directNameHead(
      db,
      query,
      conditions,
      candidateFields,
      cancelled,
    );
    if (cancelled()) return [];
    final directIds = direct?.ids ?? const <String>[];
    if (direct?.capped == true ||
        directIds.length >= boundedSkip + boundedLimit) {
      return _readSearchPage(
        db,
        directIds.skip(boundedSkip).take(boundedLimit).toList(),
        lat,
        lng,
        cancelled,
      );
    }
    final tokens = query.tokens.take(20).toList();
    final grams = query.trigrams.take(72).toList();
    final channels = <String>[
      'SELECT place_row, 300 AS weight FROM catalog_token WHERE term = ?',
    ];
    final arguments = <Object>['=${query.phrase}'];
    for (final token in tokens) {
      channels.add(
        'SELECT place_row, CASE WHEN term = ? THEN 18 ELSE 8 END AS weight '
        'FROM catalog_token WHERE term >= ? AND term < ?',
      );
      arguments.addAll([token, token, '$token\u{10ffff}']);
    }
    if (grams.isNotEmpty) {
      channels.add(
        'SELECT place_row, 1 AS weight FROM catalog_gram WHERE term IN (${_parameters(grams.length)})',
      );
      arguments.addAll(grams);
    }
    if (_useFts && query.ftsExpression != null) {
      channels.add(
        'SELECT rowid, 12 AS weight FROM catalog_fts WHERE catalog_fts MATCH ?',
      );
      arguments.add(query.ftsExpression!);
    }
    if (channels.isEmpty) return [];
    final rows = await db.rawQuery(
      '''
      WITH hits AS (${channels.join(' UNION ALL ')}),
      hit_weights AS (
        SELECT place_row, SUM(weight) AS candidate_weight
        FROM hits GROUP BY place_row
      ),
      candidates AS (
        SELECT hit_weights.place_row, hit_weights.candidate_weight
        FROM hit_weights
        CROSS JOIN catalog p ON p.rowid=hit_weights.place_row
        CROSS JOIN catalog_index i ON i.place_row=p.rowid
        WHERE ${conditions.sql}
        ORDER BY candidate_weight DESC, p.id
        LIMIT $candidateLimit
      )
      SELECT $candidateFields
      FROM candidates
      JOIN catalog p ON p.rowid=candidates.place_row
      JOIN catalog_index i ON i.place_row=p.rowid
    ''',
      [...arguments, ...conditions.args],
    );
    if (cancelled()) return [];
    final scored = await compute(_scoreCandidates, (query: query, rows: rows));
    if (cancelled()) return [];
    final directSet = directIds.toSet();
    final ordered = [
      ...directIds,
      for (final id in scored)
        if (!directSet.contains(id)) id,
    ];
    final ids = ordered.skip(boundedSkip).take(boundedLimit).toList();
    return _readSearchPage(db, ids, lat, lng, cancelled);
  }

  ({_CatalogConditions conditions, String rank, String distanceRank})
  _prepareCatalogQuery(
    PlaceFilters filters,
    CatalogSearchQuery? query, {
    bool featured = false,
    OutingVibe? legacyVibe,
    DiscoverViewport? viewport,
    DiscoverViewport? excluding,
    bool spatialIndex = true,
  }) {
    final conditions = _CatalogConditions();

    if (viewport != null) {
      _addBrowseBounds(conditions, viewport, spatialIndex: spatialIndex);
    } else if (filters.bounds case final bounds?) {
      if (DiscoverViewport.parse(bounds) case final viewport?) {
        _addBrowseBounds(conditions, viewport, spatialIndex: spatialIndex);
      } else {
        conditions.add('0');
      }
    }
    if (excluding != null) {
      _addBrowseBounds(conditions, excluding, exclude: true);
    }
    if (featured) conditions.add('p.featured = 1');
    if (legacyVibe != null) {
      conditions.add('p.legacy_vibe = ?', [legacyVibe.name]);
    }
    for (final field in {
      'p.brand': filters.brandId,
      'p.country_id': filters.geography.countryId,
      'p.governorate_id': filters.geography.governorateId,
      'p.area_id': filters.geography.areaId,
    }.entries) {
      if (field.value case final String id) {
        conditions.add('${field.key} = ?', [id]);
      }
    }
    conditions.inList('p.category', filters.categories);
    conditions.inList('i.category_group', filters.categoryGroups);
    conditions.inList('i.budget', filters.budgets);
    conditions.vibe(filters.vibes);
    if (query?.budget case final String budget) {
      conditions.add('i.budget = ?', [budget]);
    }
    for (final entry
        in (query?.constraints ?? const <String, Set<String>>{}).entries) {
      if (entry.key == 'vibe') {
        conditions.vibe(entry.value);
      } else {
        final column = switch (entry.key) {
          'category' => 'p.category',
          'category_group' => 'i.category_group',
          'brand' => 'p.brand',
          'country' || 'governorate' || 'area' => 'p.${entry.key}_id',
          _ => null,
        };
        if (column != null) conditions.inList(column, entry.value);
      }
    }
    final minRating = math.max(filters.minRating ?? 0, query?.minRating ?? 0);
    if (minRating > 0) {
      conditions.add(
        'i.average_rating >= ? AND i.rating_count > 0 AND i.rating_sum >= i.rating_count * ?',
        [minRating, minRating],
      );
    }

    String similarity(double lat, double lng) {
      const rad = math.pi / 180;
      final cos = math.cos(lat * rad);
      return '(i.x * ${cos * math.cos(lng * rad)} + '
          'i.y * ${cos * math.sin(lng * rad)} + i.z * ${math.sin(lat * rad)})';
    }

    final lat = filters.latitude, lng = filters.longitude;
    final rankLat = filters.rankingLatitude ?? lat;
    final rankLng = filters.rankingLongitude ?? lng;
    final distanceRank = rankLat == null || rankLng == null
        ? 'NULL'
        : similarity(rankLat, rankLng);
    if (lat != null && lng != null) {
      conditions.add('p.lat IS NOT NULL AND p.lng IS NOT NULL');
      if (filters.brandId == null || filters.compact) {
        final exact = similarity(lat, lng);
        final radius = filters.radiusKm.clamp(0, math.pi * 6371.0088);
        final latRange = radius * 180 / (math.pi * 6371.0088);
        conditions.add('p.lat BETWEEN ? AND ?', [
          lat - latRange,
          lat + latRange,
        ]);
        conditions.add('$exact >= ?', [math.cos(radius / 6371.0088)]);
      }
    }

    final prior = _compactState;
    final hasPrior = (prior?.priorCount ?? 0) > 0;
    final rank = hasPrior
        ? 'CASE WHEN i.rating_count > 0 THEN '
              '(i.rating_sum + ${prior!.weight * prior.priorSum / prior.priorCount})'
              '/ (i.rating_count + ${prior.weight}) ELSE 0.0 END'
        : '0.0';
    return (conditions: conditions, rank: rank, distanceRank: distanceRank);
  }

  Future<_DirectNameHead?> _directNameHead(
    Database db,
    CatalogSearchQuery query,
    _CatalogConditions conditions,
    String fields,
    bool Function() cancelled,
  ) async {
    final phrase = query.phrase;
    final term = '=$phrase';
    final upper = '$term\u{10ffff}';
    const probeSize = _directNameLimit + 64;

    Future<_DirectNameHead?> probe({bool infix = false}) async {
      final rows = await db.rawQuery(
        '''
        WITH direct_hits AS (
          SELECT place_row, MAX(CASE
            WHEN term = ? THEN ${CatalogSearchQuery.exactNameScore}
            WHEN term >= ? AND term < ? THEN ${CatalogSearchQuery.prefixNameScore}
            ELSE ${CatalogSearchQuery.infixNameScore} END) AS upper_score
          FROM catalog_token
          WHERE ${infix ? "term >= '=' AND term < '>' AND instr(term, ?) > 0" : 'term >= ? AND term < ?'}
          GROUP BY place_row
        )
        SELECT $fields, direct_hits.upper_score
        FROM direct_hits
        CROSS JOIN catalog p ON p.rowid=direct_hits.place_row
        CROSS JOIN catalog_index i ON i.place_row=p.rowid
        WHERE ${conditions.sql}
        ORDER BY upper_score DESC, rank_score DESC, rating_count DESC,
          COALESCE(distance_rank, 0) DESC, p.id
        LIMIT ?
        ''',
        [
          term,
          term,
          upper,
          if (infix) phrase else ...[term, upper],
          ...conditions.args,
          probeSize,
        ],
      );
      if (cancelled()) return null;
      return compute(_scoreDirectNames, (
        query: query,
        rows: rows,
        floor: infix
            ? CatalogSearchQuery.infixNameScore
            : CatalogSearchQuery.prefixNameScore,
        unscanned: rows.length < probeSize
            ? null
            : rows.last['upper_score'] as int,
      ));
    }

    final prefix = await probe();
    if (prefix == null ||
        prefix.capped ||
        cancelled() ||
        phrase.length < 3 ||
        phrase.contains(' ')) {
      return prefix;
    }
    // The token probe only decides whether a complete name scan is worthwhile.
    // It never restricts the names searched or the fallback candidate channels.
    final token = await db.rawQuery(
      'SELECT 1 FROM catalog_token WHERE term=? LIMIT 1',
      [phrase],
    );
    if (token.isEmpty || cancelled()) return prefix;
    return (await probe(infix: true)) ?? prefix;
  }

  Future<List<Map<String, dynamic>>> _readSearchPage(
    Database db,
    List<String> ids,
    double? lat,
    double? lng,
    bool Function() cancelled,
  ) async {
    if (ids.isEmpty) return [];
    final matches = await db.rawQuery(
      "SELECT ${PlacesLocalStore._fields},p.id AS place_id FROM catalog p "
      "WHERE ${PlacesLocalStore._active} AND p.id IN (${_parameters(ids.length)})",
      ids,
    );
    final byId = {for (final row in matches) row['place_id']: row};
    return cancelled()
        ? []
        : _decodeDistances([for (final id in ids) ?byId[id]], lat, lng);
  }
}

List<String> _scoreCandidates(
  ({CatalogSearchQuery query, List<Map<String, Object?>> rows}) input,
) {
  return _rankedIds(
    [
      for (final row in input.rows)
        (
          row: row,
          score: input.query.score(
            CatalogSearchDocument.decode(row['document'] as String),
          ),
        ),
    ].where((item) => item.score > 0).toList(),
  );
}

// Pick one result window for every page of the same search.
const _directNameLimit = 384;
typedef _DirectNameHead = ({List<String> ids, bool capped});

_DirectNameHead? _scoreDirectNames(
  ({
    CatalogSearchQuery query,
    List<Map<String, Object?>> rows,
    int floor,
    int? unscanned,
  })
  input,
) {
  final unscanned = input.unscanned;
  var guaranteed = 0;
  final matches = <_ScoredPlace>[];
  for (final row in input.rows) {
    final score = input.query.primaryPhraseScore(
      CatalogSearchDocument.decode(row['document'] as String),
    );
    if (score < input.floor) continue;
    if (unscanned == null ||
        score > unscanned ||
        (score == unscanned && row['upper_score'] == unscanned)) {
      guaranteed++;
    }
    matches.add((row: row, score: score.toDouble()));
  }
  // Aliases can overstate a row's tier. Actual scores above the unscanned
  // ceiling are safe. Equal scores are safe only in that tier's tie order.
  if (unscanned != null && guaranteed < _directNameLimit) return null;
  final ranked = _rankedIds(matches);
  return (
    ids: ranked.take(_directNameLimit).toList(),
    capped: ranked.length >= _directNameLimit,
  );
}

typedef _ScoredPlace = ({Map<String, Object?> row, double score});

List<String> _rankedIds(List<_ScoredPlace> matches) {
  matches.sort((a, b) {
    final relevance = b.score.compareTo(a.score);
    if (relevance != 0) return relevance;
    for (final field in ['rank_score', 'rating_count', 'distance_rank']) {
      final byField = ((b.row[field] as num?) ?? 0).compareTo(
        (a.row[field] as num?) ?? 0,
      );
      if (byField != 0) return byField;
    }
    return (a.row['id'] as String).compareTo(b.row['id'] as String);
  });
  return [for (final item in matches) item.row['id'] as String];
}

Future<List<Map<String, dynamic>>> _decodeDistances(
  List<Map<String, Object?>> rows,
  double? latitude,
  double? longitude,
) async {
  if (rows.isEmpty) return [];
  final decoded = await compute(_decodeRows, rows);
  if (latitude != null && longitude != null) {
    for (final row in decoded) {
      final lat = row['latitude'] as num?, lng = row['longitude'] as num?;
      if (lat == null || lng == null) continue;
      const rad = math.pi / 180;
      final a =
          math.pow(math.sin((lat - latitude) * rad / 2), 2) +
          math.cos(latitude * rad) *
              math.cos(lat * rad) *
              math.pow(math.sin((lng - longitude) * rad / 2), 2);
      row['distance_km'] = 6371.0088 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
    }
  }
  return decoded;
}
