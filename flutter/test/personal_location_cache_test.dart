import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/cache/personal_location_cache.dart';

void main() {
  sqfliteFfiInit();

  test(
    'isolates saved data and pending writes by active account and API origin',
    () async {
      final database = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
      );
      addTearDown(database.close);
      await database.execute(PersonalLocationCache.createTable);
      var owner = 'first';
      final cache = PersonalLocationCache(
        () => owner,
        'stage',
        database: database,
      );
      final otherOrigin = PersonalLocationCache(
        () => owner,
        'other',
        database: database,
      );
      const saved = {'location': 'fixture', 'latitude': 30.02};
      expect(await cache.write(owner, 'saved-view', saved), isTrue);
      expect(
        await cache.write(owner, 'saved-pending', {'draft': 'fixture'}),
        isTrue,
      );
      expect(await cache.read(owner, 'saved-view'), saved);
      expect(await otherOrigin.read(owner, 'saved-view'), isNull);
      owner = 'second';
      expect(await cache.read('first', 'saved-view'), isNull);
      expect(await cache.read(owner, 'saved-view'), isNull);
      expect(await cache.write('first', 'saved-pending', null), isFalse);
      await cache.clear('first');
      owner = 'first';
      expect(await cache.read(owner, 'saved-view'), isNull);
      expect(await cache.read(owner, 'saved-pending'), isNull);
    },
  );
}
