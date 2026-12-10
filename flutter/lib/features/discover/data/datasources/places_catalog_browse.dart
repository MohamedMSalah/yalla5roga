part of 'places_local_store.dart';

typedef DiscoverBrowseRows = ({
  List<Map<String, dynamic>> rows,
  DiscoverCardCursor? next,
});

typedef _BrowseSql = ({String sql, List<Object> args});
const _directTermWeight = 2000;

extension DiscoverCatalogBrowsing on PlacesLocalStore {
  Future<DiscoverBrowseRows> browsePage(
    PlaceFilters filters, {
    DiscoverViewport? viewport,
    DiscoverViewport? excluding,
    DiscoverCardCursor? after,
    int limit = 20,
    bool preferRating = false,
    bool Function()? cancelled,
    void Function(List<String>)? onPlan,
  }) async {
    final db = await open();
    if (db == null || cancelled?.call() == true) {
      return (rows: const <Map<String, dynamic>>[], next: null);
    }
    final state = _compactState;
    final ratings = _browseRatingRevision;
    final version =
        '${state?.generation ?? ''}:${state?.revision ?? ''}:$ratings';
    bool changed() =>
        !identical(state, _compactState) || ratings != _browseRatingRevision;
    if (after != null && after.catalogVersion != version) {
      throw StateError('Catalog cursor is obsolete');
    }
    final pageSize = limit.clamp(1, 499);
    final query = await _browseText(db, filters);
    final search = query != null && query.hasText;
    if (!search && preferRating && !filters.topRated) {
      final page = await _browseRegionalPage(
        db,
        filters,
        query,
        viewport,
        excluding,
        after,
        pageSize,
        () => cancelled?.call() == true || changed(),
        onPlan,
      );
      if (changed()) throw StateError('Catalog changed');
      return (rows: page.rows, next: _versionedKey(page.next, version));
    }
    final spatial = _browseSpatialSource(viewport);
    final prepared = _prepareCatalogQuery(
      filters.copyWith(clearBounds: true),
      query,
      viewport: viewport,
      excluding: excluding,
      spatialIndex: false,
    );
    final (:conditions, :rank, :distanceRank) = prepared;
    final preferRank = filters.topRated || preferRating;
    final rankKey = preferRank ? '-($rank)' : '-COALESCE($distanceRank, 0)';
    final tieKey = preferRank ? '-COALESCE(i.rating_count, 0)' : '-($rank)';
    Future<List<DiscoverCardCursor>> readKeys(
      _BrowseSql? hits,
      int count, {
      CatalogSearchQuery? verify,
    }) async {
      final from = hits != null
          ? 'text_hits h CROSS JOIN catalog p ON p.rowid=h.place_row '
                'CROSS JOIN catalog_index i ON i.place_row=p.rowid'
          : '${spatial == null ? 'catalog p' : '(${spatial.sql}) s CROSS JOIN catalog p ON p.rowid=s.place_row'} '
                'LEFT JOIN catalog_index i ON i.place_row=p.rowid';
      final sql =
          '''
        ${hits == null ? 'WITH' : '${hits.sql},'} ordered AS (
          SELECT p.id AS place_id, ${hits == null ? '0' : '-h.weight'} AS relevance,
            $rankKey AS rank_key, $tieKey AS tie_key
            ${verify == null ? '' : ', p.rowid AS place_row'}
          FROM $from WHERE ${conditions.sql}
        )
        SELECT place_id, relevance, rank_key, tie_key ${verify == null ? '' : ', place_row'}
        FROM ordered
        ${after == null ? '' : 'WHERE (relevance, rank_key, tie_key, place_id) > (?, ?, ?, ?)'}
        ORDER BY relevance, rank_key, tie_key, place_id
        ${verify == null ? 'LIMIT ?' : ''}
      ''';
      final args = <Object>[
        ...?(hits?.args ?? spatial?.args),
        ...conditions.args,
        if (after != null) ...[
          after.relevance,
          after.rank,
          after.tie,
          after.id,
        ],
        if (verify == null) count,
      ];
      if (onPlan != null) {
        final plan = await db.rawQuery('EXPLAIN QUERY PLAN $sql', args);
        onPlan([for (final row in plan) row['detail'] as String]);
      }
      return verify == null
          ? (await db.rawQuery(sql, args)).map(_browseKey).toList()
          : _readMatchingKeys(db, sql, args, verify, count, cancelled);
    }

    final accepted = <DiscoverCardCursor>[];
    if (!search) {
      accepted.addAll(await readKeys(null, pageSize + 1));
    } else {
      final direct = _directBrowseMatch(query);
      if (after == null || after.relevance <= -_directTermWeight) {
        accepted.addAll(
          await readKeys(
            _directBrowseHits(query, direct, spatial),
            pageSize + 1,
          ),
        );
      }
      if (accepted.length <= pageSize && cancelled?.call() != true) {
        // This stream starts after the complete direct-match tier, including
        // matching names already returned on any earlier page.
        conditions.add(
          'NOT EXISTS (SELECT 1 FROM catalog_token WHERE place_row=p.rowid '
          'AND (${direct.sql}))',
          direct.args,
        );
        accepted.addAll(
          await readKeys(
            _browseTextHits(query, spatial: spatial),
            pageSize + 1 - accepted.length,
            verify: query,
          ),
        );
      }
    }
    if (cancelled?.call() == true) {
      return (rows: const <Map<String, dynamic>>[], next: null);
    }

    final page = accepted.take(pageSize).toList(growable: false);
    final rows = await _readBrowseProjection(db, [
      for (final key in page) key.id,
    ]);
    if (cancelled?.call() == true) {
      return (rows: const <Map<String, dynamic>>[], next: null);
    }
    if (changed()) throw StateError('Catalog changed');
    return (
      rows: rows,
      next: _versionedKey(
        accepted.length > pageSize ? page.last : null,
        version,
      ),
    );
  }

  Future<DiscoverBrowseRows> _browseRegionalPage(
    Database db,
    PlaceFilters filters,
    CatalogSearchQuery? query,
    DiscoverViewport? viewport,
    DiscoverViewport? excluding,
    DiscoverCardCursor? after,
    int limit,
    bool Function() obsolete,
    void Function(List<String>)? onPlan,
  ) async {
    final criteria = filters.copyWith(clearBounds: true);
    final keys = <DiscoverCardCursor>[];
    final hasRatings =
        (_compactState?.priorCount ?? 0) > 0 || _browseRatingRevision > 0;
    // A regional view visits highly rated venues first. Both tiers seek by ID
    // within their tier so a nationwide viewport does not sort on every page.
    for (
      var tier = after?.relevance.toInt() ?? (hasRatings ? 0 : 1);
      tier < 2 && keys.length <= limit && !obsolete();
      tier++
    ) {
      final conditions = _prepareCatalogQuery(
        criteria,
        query,
        viewport: viewport,
        excluding: excluding,
        spatialIndex: false,
      ).conditions;
      if (hasRatings) {
        conditions.add(
          tier == 0
              ? 'i.average_rating >= 4.5'
              : '(i.average_rating < 4.5 OR i.average_rating IS NULL)',
        );
      }
      if (after != null && after.relevance == tier) {
        conditions.add('p.id > ?', [after.id]);
      }
      final sql =
          '''
        SELECT p.id AS place_id
        FROM catalog p INDEXED BY sqlite_autoindex_catalog_1 LEFT JOIN catalog_index i ON i.place_row=p.rowid
        WHERE ${conditions.sql}
        ORDER BY p.id LIMIT ?
      ''';
      final args = [...conditions.args, limit + 1 - keys.length];
      if (onPlan != null) {
        final plan = await db.rawQuery('EXPLAIN QUERY PLAN $sql', args);
        onPlan([for (final row in plan) row['detail'] as String]);
      }
      final rows = await db.rawQuery(sql, args);
      for (final row in rows) {
        keys.add((
          relevance: tier,
          rank: 0,
          tie: 0,
          id: row['place_id'] as String,
          catalogVersion: null,
        ));
      }
    }
    if (obsolete()) return (rows: const <Map<String, dynamic>>[], next: null);
    final page = keys.take(limit).toList(growable: false);
    final rows = await _readBrowseProjection(db, [
      for (final key in page) key.id,
    ]);
    if (obsolete()) return (rows: const <Map<String, dynamic>>[], next: null);
    return (rows: rows, next: keys.length > limit ? page.last : null);
  }

  Future<List<Map<String, dynamic>>> browseMarkerRows(
    PlaceFilters filters, {
    required DiscoverViewport viewport,
    required int grid,
    required int limit,
    bool Function()? cancelled,
    void Function(List<String>)? onPlan,
  }) async {
    final db = await open();
    if (db == null || cancelled?.call() == true) return [];
    final state = _compactState;
    final query = await _browseText(db, filters);
    if (query?.hasText == true) {
      // Text hits are validated with the same matcher as the cards.
      return (await browsePage(
        filters,
        viewport: viewport,
        limit: limit,
        cancelled: cancelled,
      )).rows;
    }
    final spatial = _browseSpatialSource(viewport);
    final from = spatial == null
        ? 'catalog p'
        : '(${spatial.sql}) s CROSS JOIN catalog p ON p.rowid=s.place_row';
    final prepared = _prepareCatalogQuery(
      filters,
      query,
      viewport: viewport,
      spatialIndex: false,
    );
    final (:conditions, :rank, :distanceRank) = prepared;
    final String sql;
    final args = <Object>[];
    if (grid > 0 && spatial != null && viewport.west <= viewport.east) {
      // Probe the grid cells directly. Dense viewports need one R*Tree lookup
      // per cell, with no sorting or model construction for the other rows.
      sql =
          '''
        WITH steps(n) AS (VALUES ${List.filled(grid, '(?)').join(',')}),
        cells(west, south, dx, dy) AS (
          SELECT ?, ?, (? - ?) / $grid, (? - ?) / $grid
        ),
        edges AS (
          SELECT west + x.n * dx AS w, south + y.n * dy AS s, dx, dy
          FROM steps x CROSS JOIN steps y CROSS JOIN cells
        )
        SELECT (
          SELECT p.id
          FROM catalog_rtree r CROSS JOIN catalog p ON p.rowid=r.place_row
          LEFT JOIN catalog_index i ON i.place_row=p.rowid
          WHERE r.north >= s AND r.south < s + dy AND r.east >= w AND r.west < w + dx
            AND p.lat >= s AND p.lat < s + dy AND p.lng >= w AND p.lng < w + dx
            AND ${conditions.sql}
          LIMIT 1
        ) AS id FROM edges
        LIMIT ?
      ''';
      args.addAll([
        for (var i = 0; i < grid; i++) i,
        viewport.west,
        viewport.south,
        viewport.east,
        viewport.west,
        viewport.north,
        viewport.south,
        ...conditions.args,
      ]);
    } else if (grid > 0) {
      // Keep a real, selectable venue per cell. Native clusters can group
      // adjacent cell representatives without receiving all catalog rows.
      sql =
          '''
        WITH cells AS (
          SELECT min(p.id) AS id
          FROM $from LEFT JOIN catalog_index i ON i.place_row=p.rowid
          WHERE ${conditions.sql}
          GROUP BY CAST((p.lat - ?) / ? AS INTEGER),
            CAST((p.lng - ? + CASE WHEN p.lng < ? THEN 360 ELSE 0 END) / ? AS INTEGER)
        )
        SELECT id FROM cells ORDER BY id LIMIT ?
      ''';
      args.addAll([
        ...?spatial?.args,
        ...conditions.args,
        viewport.south,
        viewport.height / grid,
        viewport.west,
        viewport.west,
        viewport.width / grid,
      ]);
    } else {
      sql =
          '''
        SELECT p.id FROM $from LEFT JOIN catalog_index i ON i.place_row=p.rowid
        WHERE ${conditions.sql}
        ORDER BY ${filters.topRated ? '$rank DESC, i.rating_count DESC' : 'COALESCE($distanceRank, 0) DESC'}, p.id
        LIMIT ?
      ''';
      args.addAll([...?spatial?.args, ...conditions.args]);
    }
    args.add(limit.clamp(1, 499));
    if (onPlan != null) {
      final plan = await db.rawQuery('EXPLAIN QUERY PLAN $sql', args);
      onPlan([for (final row in plan) row['detail'] as String]);
    }
    final keys = await db.rawQuery(sql, args);
    if (cancelled?.call() == true) return [];
    final rows = await _readBrowseProjection(db, [
      for (final row in keys)
        if (row['id'] case final String id) id,
    ], marker: true);
    if (!identical(state, _compactState)) throw StateError('Catalog changed');
    return rows;
  }

  Future<Map<String, dynamic>?> browseCardRow(String id) async {
    final db = await open();
    if (db == null) return null;
    return (await _readBrowseProjection(db, [id])).firstOrNull;
  }

  Future<CatalogSearchQuery?> _browseText(
    Database db,
    PlaceFilters filters,
  ) async {
    final search = filters.search.trim();
    if (search.isEmpty) return null;
    return CatalogSearchQuery(
      search,
      facetIndex: (await (_taxonomy ??= _readTaxonomy(db))).facetIndex,
    );
  }

  Future<List<DiscoverCardCursor>> _readMatchingKeys(
    Database db,
    String sql,
    List<Object> args,
    CatalogSearchQuery query,
    int limit,
    bool Function()? cancelled,
  ) async {
    const block = 160;
    final cursor = await db.rawQueryCursor(sql, args, bufferSize: block);
    final keys = <DiscoverCardCursor>[];
    final recentMatches = <String, bool>{};
    try {
      var exhausted = false;
      while (!exhausted && keys.length < limit && cancelled?.call() != true) {
        final rows = <Map<String, Object?>>[];
        while (rows.length < block && cancelled?.call() != true) {
          if (!await cursor.moveNext()) {
            exhausted = true;
            break;
          }
          rows.add(cursor.current);
        }
        if (rows.isEmpty || cancelled?.call() == true) break;
        final documents = await db.rawQuery(
          'SELECT place_row, document FROM catalog_index WHERE place_row '
          'IN (${_parameters(rows.length)})',
          [for (final row in rows) row['place_row']],
        );
        if (cancelled?.call() == true) break;
        final byRow = {
          for (final row in documents)
            row['place_row']: row['document'] as String,
        };
        final unseen = byRow.values
            .where((document) => !recentMatches.containsKey(document))
            .toSet()
            .toList(growable: false);
        if (unseen.isNotEmpty) {
          final matching = await compute(_matchingBrowseDocuments, (
            query: query,
            documents: unseen,
          ));
          for (final (index, document) in unseen.indexed) {
            recentMatches[document] = matching[index];
          }
        }
        keys.addAll(
          rows
              .where((row) => recentMatches[byRow[row['place_row']]] == true)
              .take(limit - keys.length)
              .map(_browseKey),
        );
        while (recentMatches.length > 512) {
          recentMatches.remove(recentMatches.keys.first);
        }
      }
    } finally {
      await cursor.close();
    }
    return keys;
  }

  _BrowseSql? _browseSpatialSource(DiscoverViewport? viewport) {
    if (!_useRTree || viewport == null) return null;
    final DiscoverViewport(:west, :south, :east, :north) = viewport;
    final wrapped = west > east;
    const range =
        'SELECT place_row FROM catalog_rtree '
        'WHERE north>=? AND south<=? AND east>=? AND west<=?';
    return (
      sql: wrapped ? '$range UNION $range' : range,
      args: [
        south,
        north,
        west,
        wrapped ? 180.0 : east,
        if (wrapped) ...[south, north, -180.0, east],
      ],
    );
  }

  void _addBrowseBounds(
    _CatalogConditions conditions,
    DiscoverViewport viewport, {
    bool exclude = false,
    bool spatialIndex = true,
  }) {
    final DiscoverViewport(:west, :south, :east, :north) = viewport;
    final wrapped = west > east;
    final spatial = !exclude && spatialIndex
        ? _browseSpatialSource(viewport)
        : null;
    if (spatial != null) {
      conditions.add('p.rowid IN (${spatial.sql})', spatial.args);
    }
    final longitude = wrapped
        ? '(p.lng>=? OR p.lng<=?)'
        : 'p.lng BETWEEN ? AND ?';
    if (exclude) {
      conditions.add(
        '(p.lat IS NULL OR p.lng IS NULL OR NOT (p.lat BETWEEN ? AND ? AND $longitude))',
        [south, north, west, east],
      );
    } else {
      conditions.add('p.lat BETWEEN ? AND ? AND $longitude', [
        south,
        north,
        west,
        east,
      ]);
    }
  }

  _BrowseSql _browseTextHits(CatalogSearchQuery query, {_BrowseSql? spatial}) {
    final args = <Object>[];
    final queries = <String>[];
    for (final token in query.tokens.take(20)) {
      queries.add(
        'SELECT place_row, CASE WHEN term=? THEN 40 ELSE 10 END AS weight '
        'FROM catalog_token WHERE term>=? AND term<?',
      );
      args.addAll([token, token, '$token\u{10ffff}']);
    }
    final grams = query.trigrams.take(72).toList(growable: false);
    if (grams.isNotEmpty) {
      queries.add(
        'SELECT place_row, 1 AS weight FROM catalog_gram '
        'WHERE term IN (${_parameters(grams.length)})',
      );
      args.addAll(grams);
    }
    final spatialWhere = spatial == null
        ? ''
        : 'WHERE place_row IN (${spatial.sql})';
    return (
      // Unbounded LIMIT keeps the spatial probe outside indexed term searches.
      sql:
          'WITH postings AS (${queries.join(' UNION ALL ')} LIMIT -1), text_hits AS ('
          'SELECT place_row, min(SUM(weight), ${_directTermWeight - 1}) AS weight '
          'FROM postings $spatialWhere GROUP BY place_row)',
      args: [...args, ...?spatial?.args],
    );
  }

  _BrowseSql _directBrowseMatch(CatalogSearchQuery query) {
    final name = '=${query.phrase}';
    final single = !query.phrase.contains(' ');
    return (
      sql: 'term>=? AND term<?${single ? ' OR term=?' : ''}',
      args: [name, '$name\u{10ffff}', if (single) query.phrase],
    );
  }

  _BrowseSql _directBrowseHits(
    CatalogSearchQuery query,
    _BrowseSql match,
    _BrowseSql? spatial,
  ) => (
    sql:
        '''
      WITH text_hits AS (
        SELECT place_row, MAX(CASE
          WHEN term=? THEN 10000
          WHEN term=? THEN $_directTermWeight ELSE 5000 END) AS weight
        FROM catalog_token
        WHERE (${match.sql}) ${spatial == null ? '' : 'AND place_row IN (${spatial.sql})'}
        GROUP BY place_row
      )
    ''',
    args: ['=${query.phrase}', query.phrase, ...match.args, ...?spatial?.args],
  );

  Future<List<Map<String, dynamic>>> _readBrowseProjection(
    Database db,
    List<String> ids, {
    bool marker = false,
  }) async {
    if (ids.isEmpty) return [];
    final fields = [..._markerFields, if (!marker) ..._cardFields];
    final json = await (_jsonAvailable ??= _supportsJson(db));
    final selection = json
        ? fields
              .map((field) => "json_extract(p.data, '\$.$field') AS $field")
              .join(',')
        : 'p.data';
    final rows = await db.rawQuery(
      'SELECT p.id, p.lat AS latitude, p.lng AS longitude, p.category AS category_id, '
      'p.legacy_vibe AS vibe, $selection '
      'FROM catalog p WHERE ${PlacesLocalStore._active} AND p.id IN (${_parameters(ids.length)})',
      ids,
    );
    final projected = json
        ? _browseJsonRows(rows)
        : await compute(_browseLegacyRows, (rows: rows, fields: fields));
    final byId = {for (final row in projected) row['id']: row};
    if (!marker) {
      final brands = projected
          .map((row) => row['brand_id'])
          .whereType<String>()
          .toSet();
      if (brands.isNotEmpty) {
        final counts = await db.rawQuery(
          'SELECT p.brand, count(*) AS branches FROM catalog p '
          'WHERE ${PlacesLocalStore._active} AND p.brand IN (${_parameters(brands.length)}) '
          'GROUP BY p.brand',
          brands.toList(growable: false),
        );
        final byBrand = {
          for (final row in counts) row['brand']: row['branches'],
        };
        for (final row in projected) {
          row['branch_count'] ??= byBrand[row['brand_id']];
        }
      }
    }
    return [for (final id in ids) ?byId[id]];
  }
}

const _markerFields = ['name', 'name_en', 'name_ar', 'map_pin_asset_key'];
const _cardFields = [
  'area',
  'area_id',
  'address',
  'governorate_id',
  'country_id',
  'governorate_name_en',
  'governorate_name_ar',
  'cover_image_url',
  'image_url',
  'coverImageUrl',
  'imageUrl',
  'brand_id',
  'brand_name',
  'branch_name',
  'branch_count',
  'vibes',
  'rating_statistics',
  'source',
  'status',
  'price_level',
];

Future<bool> _supportsJson(Database db) async {
  try {
    await db.rawQuery("SELECT json_extract('{}', '\$.test')");
    return true;
  } on DatabaseException catch (error) {
    if (!error.toString().contains('no such function')) rethrow;
    return false;
  }
}

List<Map<String, dynamic>> _browseJsonRows(List<Map<String, Object?>> rows) => [
  for (final row in rows)
    {
      for (final entry in row.entries)
        entry.key: switch (entry.key) {
          'vibes' || 'rating_statistics' when entry.value is String =>
            jsonDecode(entry.value as String),
          _ => entry.value,
        },
    },
];

List<Map<String, dynamic>> _browseLegacyRows(
  ({List<Map<String, Object?>> rows, List<String> fields}) input,
) => [
  for (final row in input.rows)
    {
      'id': row['id'],
      'latitude': row['latitude'],
      'longitude': row['longitude'],
      'category_id': row['category_id'],
      'vibe': row['vibe'],
      ..._projectLegacyRow(row, input.fields),
    },
];

Map<String, dynamic> _projectLegacyRow(
  Map<String, Object?> row,
  List<String> fields,
) {
  final data = _decodeRow(row);
  return {for (final field in fields) field: data[field]};
}

DiscoverCardCursor _browseKey(Map<String, Object?> row) => (
  relevance: row['relevance'] as num,
  rank: row['rank_key'] as num,
  tie: row['tie_key'] as num,
  id: row['place_id'] as String,
  catalogVersion: null,
);

DiscoverCardCursor? _versionedKey(DiscoverCardCursor? key, String version) =>
    key == null
    ? null
    : (
        relevance: key.relevance,
        rank: key.rank,
        tie: key.tie,
        id: key.id,
        catalogVersion: version,
      );

List<bool> _matchingBrowseDocuments(
  ({CatalogSearchQuery query, List<String> documents}) input,
) => [
  for (final document in input.documents)
    input.query.score(CatalogSearchDocument.decode(document)) > 0,
];
