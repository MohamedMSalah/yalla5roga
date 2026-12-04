part of 'places_local_store.dart';

Future<void> _createLocalIndexes(Database db) async {
  await db.execute('''
    CREATE TABLE compact_state (
      id INTEGER PRIMARY KEY CHECK (id = 1), generation TEXT NOT NULL,
      revision TEXT NOT NULL, cursor TEXT NOT NULL, weight REAL NOT NULL,
      prior_sum REAL NOT NULL, prior_count INTEGER NOT NULL,
      exact INTEGER NOT NULL DEFAULT 0 CHECK (exact IN (0, 1))
    )
  ''');
  await db.execute('''
    CREATE TABLE catalog_details (
      id TEXT PRIMARY KEY, data TEXT NOT NULL, stored_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE catalog_index (
      place_row INTEGER PRIMARY KEY, document TEXT NOT NULL,
      budget TEXT, category_group TEXT, rating_count INTEGER NOT NULL,
      rating_sum REAL NOT NULL, average_rating REAL,
      x REAL, y REAL, z REAL
    )
  ''');
  await db.execute(
    'CREATE INDEX catalog_rank_filter ON catalog_index(average_rating, place_row)',
  );
  await db.execute(
    'CREATE INDEX catalog_budget ON catalog_index(budget, place_row)',
  );
  await db.execute(
    'CREATE INDEX catalog_group ON catalog_index(category_group, place_row)',
  );
  final columns = (await db.rawQuery('PRAGMA table_info(catalog)'))
      .map((column) => column['name'])
      .toSet();
  for (final field in ['category', 'country_id', 'governorate_id', 'area_id']) {
    if (columns.contains(field)) {
      final keys = field == 'area_id' && columns.contains('updated')
          ? 'area_id, updated DESC, id'
          : field;
      await db.execute(
        "CREATE INDEX catalog_$field ON catalog($keys) WHERE kind='place' AND data IS NOT NULL",
      );
    }
  }
  for (final table in ['catalog_token', 'catalog_gram', 'catalog_vibe']) {
    await db.execute('''
      CREATE TABLE $table (term TEXT NOT NULL, place_row INTEGER NOT NULL,
        PRIMARY KEY(term, place_row)) WITHOUT ROWID
    ''');
    await db.execute('CREATE INDEX ${table}_row ON $table(place_row)');
  }

  final cleanup = <String>[
    for (final table in [
      'catalog_index',
      'catalog_token',
      'catalog_gram',
      'catalog_vibe',
    ])
      'DELETE FROM $table WHERE place_row = old.rowid;',
  ];
  try {
    // Queries use single-column terms and prefixes. Positions and document
    // lengths are unnecessary because relevance is scored after retrieval.
    await db.execute(
      'CREATE VIRTUAL TABLE catalog_fts USING fts5(terms, detail=none, columnsize=0)',
    );
    cleanup.add('DELETE FROM catalog_fts WHERE rowid = old.rowid;');
  } on DatabaseException catch (error) {
    if (!error.toString().contains('no such module')) rethrow;
  }
  if (columns.contains('lat') && columns.contains('lng')) {
    try {
      await db.execute('''
        CREATE VIRTUAL TABLE catalog_rtree USING rtree(
          place_row, south, north, west, east
        )
      ''');
      cleanup.add('DELETE FROM catalog_rtree WHERE place_row = old.rowid;');
      const add = '''
        INSERT INTO catalog_rtree VALUES(new.rowid, new.lat, new.lat, new.lng, new.lng);
      ''';
      await db.execute('''
        CREATE TRIGGER catalog_spatial_insert AFTER INSERT ON catalog
        WHEN new.kind = 'place' AND new.lat IS NOT NULL AND new.lng IS NOT NULL
        BEGIN $add END
      ''');
      await db.execute('''
        CREATE TRIGGER catalog_spatial_update AFTER UPDATE OF lat, lng, kind ON catalog
        WHEN new.kind = 'place'
        BEGIN
          DELETE FROM catalog_rtree WHERE place_row = old.rowid;
          INSERT INTO catalog_rtree
            SELECT new.rowid, new.lat, new.lat, new.lng, new.lng
            WHERE new.lat IS NOT NULL AND new.lng IS NOT NULL;
        END
      ''');
      await db.execute('''
        INSERT INTO catalog_rtree
          SELECT rowid, lat, lat, lng, lng FROM catalog
          WHERE kind = 'place' AND lat IS NOT NULL AND lng IS NOT NULL
      ''');
    } on DatabaseException catch (error) {
      if (!error.toString().contains('no such module')) rethrow;
    }
  }
  await db.execute('''
    CREATE TRIGGER catalog_index_delete AFTER DELETE ON catalog
    WHEN old.kind IN ('place', 'stage:place') BEGIN ${cleanup.join('\n')} END
  ''');
}

Future<void> _upgradeCatalogAreaIndex(Database db) async {
  final columns = (await db.rawQuery('PRAGMA table_info(catalog)'))
      .map((row) => row['name'])
      .toSet();
  if (!columns.containsAll({'area_id', 'updated'})) return;
  await db.execute('DROP INDEX IF EXISTS catalog_area_id');
  await db.execute(
    "CREATE INDEX catalog_area_id ON catalog(area_id, updated DESC, id) WHERE kind='place' AND data IS NOT NULL",
  );
}

const _facetKinds = [
  'country',
  'governorate',
  'area',
  'category_group',
  'category',
  'vibe',
  'brand',
];

class _CatalogTaxonomy {
  _CatalogTaxonomy(this.terms);

  final Map<String, Map<String, List<String>>> terms;

  late final facetIndex = CatalogSearchFacetIndex(facets);

  Iterable<CatalogSearchFacet> get facets sync* {
    for (final kind in terms.entries) {
      for (final row in kind.value.entries) {
        yield CatalogSearchFacet(kind: kind.key, id: row.key, terms: row.value);
      }
    }
  }

  List<String> labels(String kind, Object? id) => terms[kind]?[id] ?? const [];
}

Future<_CatalogTaxonomy> _readTaxonomy(
  DatabaseExecutor db, {
  bool staged = false,
}) async {
  final rows = await db.query(
    'catalog',
    columns: ['kind', 'id', 'data'],
    where: 'kind IN (${_parameters(_facetKinds.length)}) AND data IS NOT NULL',
    whereArgs: [for (final kind in _facetKinds) staged ? 'stage:$kind' : kind],
  );
  final terms = <String, Map<String, List<String>>>{};
  for (final row in rows) {
    final data = _decodeRow(row);
    terms.putIfAbsent(
      (row['kind'] as String).replaceFirst('stage:', ''),
      () => {},
    )[row['id'] as String] = [
      ...[data['name_en'], data['name_ar'], data['name']].whereType<String>(),
      for (final alias in (data['aliases'] as List? ?? const []))
        if (alias is String)
          alias
        else if (alias is Map && alias['name'] is String)
          alias['name'] as String,
    ];
  }
  return _CatalogTaxonomy(terms);
}

String _parameters(int length) => List.filled(length, '?').join(',');

String? _budget(Object? price) => switch (price) {
  'free' || 'budget' => 'low',
  'moderate' => 'medium',
  'expensive' || 'luxury' => 'high',
  _ => null,
};

class _CatalogIndexedPlace {
  _CatalogIndexedPlace(
    this.rowId,
    CatalogSearchDocument document,
    this.fields,
    this.vibes,
  ) : tokens = document.indexTokens.toList(growable: false),
      grams = document.trigrams,
      fullText = document.tokens.join(' ');
  final int rowId;
  final List<String> tokens;
  final Set<String> grams;
  final String fullText;
  final Map<String, Object?> fields;
  final List<String> vibes;
}

List<_CatalogIndexedPlace> _prepareIndexes(
  ({List<Map<String, Object?>> rows, _CatalogTaxonomy taxonomy}) input,
) {
  final indexText = CatalogSearchIndexText();
  return [
    for (final row in input.rows)
      _prepareIndex(
        row['rid'] as int,
        _decodeRow(row),
        input.taxonomy,
        indexText,
      ),
  ];
}

_CatalogIndexedPlace _prepareIndex(
  int rowId,
  Map<String, dynamic> place,
  _CatalogTaxonomy taxonomy,
  CatalogSearchIndexText indexText,
) {
  const rad = math.pi / 180;
  final lat = (place['latitude'] as num?)?.toDouble();
  final lng = (place['longitude'] as num?)?.toDouble();
  final cosLat = lat == null ? 0.0 : math.cos(lat * rad);
  final statistics = place['rating_statistics'] as Map?;
  final count = (statistics?['ratingCount'] as num?)?.toInt() ?? 0;
  final parsedStatistics = PlaceRatingStatisticsModel.tryFromJson(
    place['rating_statistics'],
  );
  final sum =
      (statistics?['ratingSum'] as num?)?.toDouble() ??
      (parsedStatistics == null
          ? 0.0
          : _distributionSum(parsedStatistics.distribution).toDouble());
  final vibes = (place['vibes'] as List? ?? const [])
      .whereType<String>()
      .toList();
  final document = CatalogSearchDocument.fromRecord({
    ...place,
    'aliases': [
      ...(place['aliases'] as List? ?? const []).whereType<String>(),
      ...taxonomy.labels('brand', place['brand_id']),
    ],
    'search_geography': [
      ...taxonomy.labels('country', place['country_id']),
      ...taxonomy.labels('governorate', place['governorate_id']),
      ...taxonomy.labels('area', place['area_id']),
      if (place['area'] case final String area) area,
    ],
    'search_category': [
      ...taxonomy.labels('category', place['category_id']),
      ...taxonomy.labels('category_group', place['category_group_id']),
    ],
    'search_vibes': [
      for (final vibe in vibes) ...taxonomy.labels('vibe', vibe),
    ],
  }, indexText: indexText);
  return _CatalogIndexedPlace(rowId, document, {
    'place_row': rowId,
    'document': document.encode(),
    'budget': _budget(place['price_level']),
    'category_group': place['category_group_id'],
    'rating_count': count,
    'rating_sum': sum,
    'average_rating': count > 0 ? sum / count : null,
    'x': lng == null ? null : cosLat * math.cos(lng * rad),
    'y': lng == null ? null : cosLat * math.sin(lng * rad),
    'z': lat == null ? null : math.sin(lat * rad),
  }, vibes);
}

class _CatalogConditions {
  final predicates = <String>[PlacesLocalStore._active];
  final args = <Object>[];

  void add(String sql, [Iterable<Object> arguments = const []]) {
    predicates.add(sql);
    args.addAll(arguments);
  }

  void inList(String field, Set<String> values) {
    if (values.isEmpty) return;
    add('$field IN (${_parameters(values.length)})', values);
  }

  void vibe(Set<String> values) {
    if (values.isEmpty) return;
    add(
      'EXISTS (SELECT 1 FROM catalog_vibe v WHERE v.place_row=p.rowid '
      'AND v.term IN (${_parameters(values.length)}))',
      values,
    );
  }

  String get sql => predicates.join(' AND ');
}

extension _CatalogIndex on PlacesLocalStore {
  Future<void> _reindexRecords(
    DatabaseExecutor db,
    Iterable<String> ids, {
    required _CatalogTaxonomy taxonomy,
  }) async {
    final unique = ids.toSet().toList();
    for (var offset = 0; offset < unique.length; offset += 160) {
      final batchIds = unique.skip(offset).take(160).toList();
      final rows = await db.rawQuery(
        "SELECT rowid AS rid, data FROM catalog WHERE kind='place' AND id IN (${_parameters(batchIds.length)})",
        batchIds,
      );
      await _writeIndexes(db, rows, taxonomy);
    }
  }

  Future<void> _writeIndexes(
    DatabaseExecutor db,
    List<Map<String, Object?>> rows,
    _CatalogTaxonomy taxonomy, {
    bool replaceExisting = true,
  }) async {
    if (rows.isEmpty) return;
    final indexed = await compute(_prepareIndexes, (
      rows: rows,
      taxonomy: taxonomy,
    ));
    if (indexed.isEmpty) return;
    final batch = db.batch();
    final postings = <String, Map<String, List<int>>>{
      'catalog_token': {},
      'catalog_gram': {},
      'catalog_vibe': {},
    };
    if (replaceExisting) {
      final rowIds = indexed
          .map((place) => place.rowId)
          .toList(growable: false);
      final placeholders = _parameters(rowIds.length);
      for (final table in postings.keys) {
        batch.delete(
          table,
          where: 'place_row IN ($placeholders)',
          whereArgs: rowIds,
        );
      }
      if (_useFts) {
        batch.delete(
          'catalog_fts',
          where: 'rowid IN ($placeholders)',
          whereArgs: rowIds,
        );
      }
    }

    final columns = indexed.first.fields.keys.toList(growable: false);
    _queueCatalogRows(
      batch,
      'catalog_index',
      columns,
      indexed,
      (place) => [for (final column in columns) place.fields[column]],
      replace: true,
    );
    if (_useFts) {
      _queueCatalogRows(
        batch,
        'catalog_fts',
        const ['rowid', 'terms'],
        indexed,
        (place) => [place.rowId, place.fullText],
      );
    }

    void collect(String table, Iterable<String> terms, int rowId) {
      final rowsByTerm = postings[table]!;
      for (final term in terms) {
        rowsByTerm.putIfAbsent(term, () => []).add(rowId);
      }
    }

    for (final place in indexed) {
      collect('catalog_token', place.tokens, place.rowId);
      collect('catalog_gram', place.grams, place.rowId);
      collect('catalog_vibe', place.vibes, place.rowId);
    }
    // The primary keys start with the term. Inserting adjacent postings
    // together reduces page churn while retaining every existing posting.
    for (final table in postings.entries) {
      var arguments = <Object>[];

      void flush() {
        final slots = List.filled(arguments.length ~/ 2, '(?,?)').join(',');
        batch.rawInsert(
          'INSERT OR IGNORE INTO ${table.key}(term,place_row) VALUES $slots',
          arguments,
        );
        arguments = [];
      }

      for (final term in table.value.keys.toList()..sort()) {
        for (final rowId in table.value[term]!) {
          arguments
            ..add(term)
            ..add(rowId);
          if (arguments.length == _catalogInsertParameters) flush();
        }
      }
      if (arguments.isNotEmpty) flush();
    }
    await batch.commit(noResult: true);
  }

  Future<void> _backfillIndexes(Database db) async {
    if ((await db.rawQuery(
      "SELECT 1 FROM catalog WHERE kind='place' AND rowid NOT IN (SELECT place_row FROM catalog_index) LIMIT 1",
    )).isEmpty) {
      return;
    }
    final taxonomy = await _readTaxonomy(db);
    await db.transaction(
      (tx) => _indexSelection(
        tx,
        taxonomy,
        where: 'rowid NOT IN (SELECT place_row FROM catalog_index)',
      ),
    );
  }

  Future<void> _indexSelection(
    DatabaseExecutor db,
    _CatalogTaxonomy taxonomy, {
    String kind = 'place',
    String where = '1',
    List<Object?> args = const [],
    void Function(int places)? onIndexed,
  }) async {
    var after = -1;
    var indexed = 0;
    final staged = kind == 'stage:place';
    final block = staged ? 640 : 160;
    // Staged rows are appended in rowid order. The (kind, id) index would
    // revisit and sort the remaining staged rows on every page.
    final source = staged ? 'catalog NOT INDEXED' : 'catalog';
    for (;;) {
      final rows = await db.rawQuery(
        'SELECT rowid AS rid, data FROM $source WHERE kind=? AND rowid>? AND ($where) ORDER BY rowid LIMIT $block',
        [kind, after, ...args],
      );
      if (rows.isEmpty) return;
      await _writeIndexes(db, rows, taxonomy, replaceExisting: !staged);
      after = rows.last['rid'] as int;
      indexed += rows.length;
      onIndexed?.call(indexed);
    }
  }
}

// Remain below the SQLite parameter limit on older Android builds.
const _catalogInsertParameters = 700;

void _queueCatalogRows(
  Batch batch,
  String table,
  List<String> columns,
  List<_CatalogIndexedPlace> places,
  List<Object?> Function(_CatalogIndexedPlace) values, {
  bool replace = false,
}) {
  final row = '(${_parameters(columns.length)})';
  final limit = _catalogInsertParameters ~/ columns.length;
  final insert = replace ? 'INSERT OR REPLACE' : 'INSERT';
  final columnList = columns.join(',');
  for (var start = 0; start < places.length; start += limit) {
    final end = math.min(start + limit, places.length);
    final slots = List.filled(end - start, row).join(',');
    batch.rawInsert('$insert INTO $table($columnList) VALUES $slots', [
      for (var i = start; i < end; i++) ...values(places[i]),
    ]);
  }
}
