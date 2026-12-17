import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/entities/catalog_search_text.dart';
import '../../domain/entities/place_catalog.dart';
import 'places_local_store.dart';
import 'retained_files.dart' if (dart.library.io) 'retained_files_io.dart';

typedef PlaceRow = Map<String, dynamic>;

/// One active account per public store. Private pins live in the separate private database.
class RetainedPlaces {
  RetainedPlaces(this.store, {this.target = 100000000, this.limit = 5000});
  final PlacesLocalStore store;
  final int target, limit;
  String scope(String? uid) =>
      sha256.convert(utf8.encode(uid ?? '')).toString();
  Future<Database?>? _ready;
  Future<Database?> ready() => _ready ??= _prepare();
  Future<Database?> _prepare() async {
    final db = await store.open();
    if (db == null) return null;
    await db.execute('''CREATE TABLE IF NOT EXISTS retained(
  id TEXT PRIMARY KEY, lat INTEGER,lng INTEGER,category TEXT,terms TEXT,payload TEXT,
  nearby INTEGER NOT NULL DEFAULT 0,outing INTEGER NOT NULL DEFAULT 0,visited INTEGER NOT NULL DEFAULT 0,
  available INTEGER NOT NULL DEFAULT 0) WITHOUT ROWID''');
    await db.execute('''CREATE TABLE IF NOT EXISTS retained_state(
   singleton INTEGER PRIMARY KEY CHECK(singleton=1),owner TEXT,cursor TEXT,revision TEXT,stamp INTEGER,limited INTEGER,
   anchor TEXT, history_cursor TEXT, previous_until INTEGER)''');
    final flags = await db.rawQuery('PRAGMA table_info(retained)');
    for (final flag in ['saved', 'upcoming', 'referenced']) {
      if (!flags.any((column) => column['name'] == flag)) {
        await db.execute('ALTER TABLE retained ADD COLUMN $flag INTEGER NOT NULL DEFAULT 0');
      }
    }
    final columns = await db.rawQuery('PRAGMA table_info(retained_state)');
    if (!columns.any((column) => column['name'] == 'history_limited')) {
      await db.execute(
        'ALTER TABLE retained_state ADD COLUMN history_limited INTEGER NOT NULL DEFAULT 0',
      );
    }
    final page = Sqflite.firstIntValue(await db.rawQuery('PRAGMA page_size'))!;
    await db.rawQuery('PRAGMA max_page_count=${target * 44 ~/ 100 ~/ page}');
    await db.rawQuery('PRAGMA journal_size_limit=1048576');
    return db;
  }

  Future<int> bytes() async {
    final db = await ready();
    return db == null ? 0 : catalogFilesBytes(db.path);
  }

  Future<PlaceRow?> state(String? uid) async {
    final db = await ready();
    if (db == null) return null;
    return (await db.query(
      'retained_state',
      where: 'owner=?',
      whereArgs: [scope(uid)],
    )).firstOrNull;
  }

  Future<void> switchAccount(String? uid) async {
    final db = await ready();
    if (db == null) return;
    await db.transaction((tx) async {
      final old = (await tx.query('retained_state')).firstOrNull;
      if (old != null && old['owner'] != scope(uid)) {
        await tx.delete('retained');
        await tx.delete('retained_state');
      }
    });
  }

  // Preserve the current membership and cursor even if the next write fails.
  Future<int> _ensureHeadroom(Database db, String? uid) async {
    var size = await bytes();
    if (size <= target * .44) return size;
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    size = await bytes();
    if (size <= target * .44) return size;
    final reclaimed = await db.transaction((tx) async {
      final count = await tx.rawUpdate(
        'UPDATE retained SET nearby=0 WHERE nearby=2 AND '
        'EXISTS(SELECT 1 FROM retained_state WHERE owner=?)',
        [scope(uid)],
      );
      if (count > 0) {
        await tx.execute(
          'DELETE FROM retained WHERE nearby=0 AND outing=0 AND visited=0 '
          'AND saved=0 AND upcoming=0 AND referenced=0',
        );
        await tx.update('retained_state', {'previous_until': null});
      }
      return count;
    });
    if (reclaimed > 0 ||
        Sqflite.firstIntValue(await db.rawQuery('PRAGMA freelist_count'))! > 0) {
      await db.execute('VACUUM');
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      size = await bytes();
    }
    if (size > target * .44) {
      throw StateError('Insufficient catalog headroom for retained places');
    }
    // SQLite cannot lower max_page_count below the old file size.
    final page = Sqflite.firstIntValue(await db.rawQuery('PRAGMA page_size'))!;
    await db.rawQuery('PRAGMA max_page_count=${target * 44 ~/ 100 ~/ page}');
    return size;
  }

  Future<void> apply(
    String? uid,
    PlaceRow reply, {
    required bool history,
    String? cursor,
    String? anchor,
  }) async {
    final db = await ready();
    if (db == null) return;
    final rows = (reply['rows'] as List).cast<PlaceRow>();
    final removed = ((reply['removed'] ?? const []) as List).cast<String>();
    if (rows.length > (history ? 1000 : limit) ||
        removed.length > (history ? 1000 : limit) ||
        reply['cursor'] is! String ||
        reply['reset'] is! bool ||
        rows.map((r) => r['id']).toSet().length != rows.length ||
        (!history && reply['revision'] is! String)) {
      throw const FormatException('Invalid retention page');
    }
    final size = await _ensureHeadroom(db, uid);
    await db.transaction((tx) async {
      final old = (await tx.query('retained_state')).firstOrNull;
      if (old?['owner'] != scope(uid)) {
        await tx.delete('retained');
        await tx.insert('retained_state', {
          'singleton': 1,
          'owner': scope(uid),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      final move =
          !history &&
          reply['reset'] == true &&
          anchor != null &&
          old?['anchor'] != anchor;
      final keepPrevious =
          old?['owner'] == scope(uid) &&
          old?['revision'] == reply['revision'] &&
          size < target * .35 &&
          rows.length < limit;
      if (!history &&
          (!keepPrevious ||
              move ||
              (old?['previous_until'] as int? ?? 0) < now)) {
        await tx.execute('UPDATE retained SET nearby=0 WHERE nearby=2');
      }
      if (history) {
        if (reply['reset'] != false) {
          await tx.execute(
            'UPDATE retained SET outing=0,visited=0,saved=0,upcoming=0,referenced=0 WHERE outing=1 OR visited=1 OR saved=1 OR upcoming=1 OR referenced=1',
          );
        } else if (cursor == null ||
            old?['history_cursor'] != cursor ||
            old?['owner'] != scope(uid)) {
          throw StateError('Lost history base');
        }
        await tx.update('retained_state', {
          'history_cursor': reply['cursor'],
          'history_limited': reply['limited'] == true ? 1 : 0,
        });
      } else if (reply['reset'] == true) {
        if (move && keepPrevious) {
          await tx.execute('UPDATE retained SET nearby=2 WHERE nearby=1');
          await tx.update('retained_state', {
            'previous_until': now + const Duration(hours: 6).inMilliseconds,
          });
        } else {
          await tx.execute('UPDATE retained SET nearby=0');
        }
      } else if (cursor == null ||
          old?['cursor'] != cursor ||
          old?['owner'] != scope(uid)) {
        throw StateError('Lost delta base');
      }
      var batch = tx.batch();
      var queued = 0;
      for (final id in removed) {
        batch.rawUpdate(
          history
              ? 'UPDATE retained SET outing=0,visited=0,saved=0,upcoming=0,referenced=0 WHERE id=?'
              : 'UPDATE retained SET nearby=0 WHERE id=?',
          [id],
        );
      }
      for (final row in rows) {
        if (++queued % 250 == 0) {
          await batch.commit(noResult: true);
          batch = tx.batch();
        }
        final id = row['id'] as String;
        if (id.isEmpty) throw const FormatException('Missing identity');
        // Older servers only return past participation and verified arrivals.
        final reasons = [
          history && row['outing'] != false ? 1 : 0,
          history && row['visited'] == true ? 1 : 0,
          history && row['saved'] == true ? 1 : 0,
          history && row['upcoming'] == true ? 1 : 0,
          history && row['referenced'] == true ? 1 : 0,
        ];
        const updateReasons = 'outing=excluded.outing,visited=excluded.visited,'
            'saved=excluded.saved,upcoming=excluded.upcoming,referenced=excluded.referenced';
        if (history && row['available'] == false) {
          batch.rawUpdate(
            'UPDATE retained SET lat=NULL,lng=NULL,category=NULL,terms=NULL,payload=NULL WHERE id=?',
            [id],
          );
          batch.rawInsert(
            '''INSERT INTO retained(id,outing,visited,saved,upcoming,referenced) VALUES (?,?,?,?,?,?)
     ON CONFLICT(id) DO UPDATE SET $updateReasons,available=0,nearby=0''',
            [id, ...reasons],
          );
          continue;
        }
        final lat = (row['latitude'] as num).toDouble(),
            lng = (row['longitude'] as num).toDouble();
        if (lat.abs() > 90 || lng.abs() > 180 || row['name'] is! String)
          throw const FormatException('Bad place');
        final payload = jsonEncode({
          for (final key in [
            'name',
            'name_ar',
            'name_en',
            'brand_id',
            'category_group_id',
            'area_id',
            'governorate_id',
            'country_id',
            'map_pin_asset_key',
            'vibes',
          ])
            if (row[key] != null) key: row[key],
        });
        if (utf8.encode(payload).length > 4096)
          throw const FormatException('Oversize place');
        final terms = normalizeCatalogText(
          [
            row['name'],
            row['name_ar'],
            row['name_en'],
          ].whereType<String>().join(' '),
        );
        batch.rawInsert(
          '''INSERT INTO retained(id,lat,lng,category,terms,payload,nearby,outing,visited,saved,upcoming,referenced,available) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,1)
      ON CONFLICT(id) DO UPDATE SET lat=excluded.lat,lng=excluded.lng,category=excluded.category,
      terms=excluded.terms,payload=excluded.payload,available=1,
      ${history ? updateReasons : 'nearby=1'}''',
          [
            id,
            (lat * 1e6).round(),
            (lng * 1e6).round(),
            row['category_id'],
            terms,
            payload,
            history ? 0 : 1,
            ...reasons,
          ],
        );
      }
      await batch.commit(noResult: true);
      if (!history) {
        await tx.rawUpdate(
          '''UPDATE retained SET nearby=0 WHERE id IN
       (SELECT id FROM retained WHERE nearby=2 ORDER BY id LIMIT -1 OFFSET
         (SELECT max(0,?-count(*)) FROM retained WHERE nearby=1))''',
          [limit],
        );
      }
      await tx.execute(
        'DELETE FROM retained WHERE nearby=0 AND outing=0 AND visited=0 AND saved=0 AND upcoming=0 AND referenced=0',
      );
      if (Sqflite.firstIntValue(
            await tx.rawQuery('SELECT count(*) FROM retained WHERE nearby=1'),
          )! >
          limit)
        throw StateError('Nearby overflow');
      if (!history) {
        await tx.update('retained_state', {
          'cursor': reply['cursor'],
          'revision': reply['revision'],
          'stamp': DateTime.now().millisecondsSinceEpoch,
          'limited': reply['limited'] == true ? 1 : 0,
          'anchor': anchor,
        });
      }
    });
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
  }

  Future<List<PlaceRow>> query(
    String? uid,
    PlaceFilters filters, {
    int cap = 160,
    int skip = 0,
    String? id,
  }) async {
    final db = await ready();
    if (db == null) return [];
    final where = [
      'available=1',
      '(nearby<>2 OR outing=1 OR visited=1 OR saved=1 OR upcoming=1 OR referenced=1 OR (SELECT previous_until FROM retained_state)>?)',
      'EXISTS(SELECT 1 FROM retained_state WHERE owner=?)',
    ];
    final args = <Object?>[DateTime.now().millisecondsSinceEpoch, scope(uid)];
    if (id != null) {
      where.add('id=?');
      args.add(id);
    }
    if (filters.bounds case final bounds?) {
      final b = bounds
          .split(',')
          .map((s) => (double.parse(s) * 1e6).round())
          .toList();
      where.add(
        'lat BETWEEN ? AND ? AND (lng>=? ${b[0] <= b[2] ? 'AND' : 'OR'} lng<=?)',
      );
      args.addAll([b[1], b[3], b[0], b[2]]);
    }
    if (filters.categories.isNotEmpty) {
      where.add(
        'category IN (${List.filled(filters.categories.length, '?').join(',')})',
      );
      args.addAll(filters.categories);
    }
    for (final term in normalizeCatalogText(
      filters.search,
    ).split(' ').where((s) => s.isNotEmpty).take(10)) {
      where.add('instr(terms,?)>0');
      args.add(term);
    }
    final result = <PlaceRow>[];
    // Apply offset after filtering. Plain saved-list pages need only one SQL batch.
    final postFilter =
        filters.geography.governorateId != null ||
        filters.geography.areaId != null ||
        filters.brandId != null ||
        filters.vibes.isNotEmpty ||
        filters.categoryGroups.isNotEmpty;
    final start = postFilter ? 0 : skip;
    var remainingSkip = skip - start;
    for (var offset = start; result.length < cap; offset += 200) {
      final rows = await db.query(
        'retained',
        where: where.join(' AND '),
        whereArgs: args,
        limit: 200,
        offset: offset,
        orderBy: '(nearby=1) DESC,id',
      );
      for (final r in rows) {
        final data = jsonDecode(r['payload'] as String) as PlaceRow;
        if (filters.geography.governorateId != null &&
                filters.geography.governorateId != data['governorate_id'] ||
            filters.geography.areaId != null &&
                filters.geography.areaId != data['area_id'] ||
            filters.brandId != null && filters.brandId != data['brand_id'] ||
            filters.categoryGroups.isNotEmpty &&
                !filters.categoryGroups.contains(data['category_group_id']) ||
            filters.vibes.isNotEmpty &&
                !(data['vibes'] as List? ?? []).any(filters.vibes.contains))
          continue;
        if (remainingSkip > 0) {
          remainingSkip--;
          continue;
        }
        result.add({
          ...data,
          'id': r['id'],
          'latitude': (r['lat'] as int) / 1e6,
          'longitude': (r['lng'] as int) / 1e6,
          'category_id': r['category'],
        });
        if (result.length == cap) break;
      }
      if (rows.length < 200) break;
    }
    return result;
  }
}
