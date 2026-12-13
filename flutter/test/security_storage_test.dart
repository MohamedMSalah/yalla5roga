import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';
import 'package:yalla_5roga/core/cache/private_preferences.dart';
import 'package:yalla_5roga/core/security/secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Database db;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute(
      'CREATE TABLE private_kv (k TEXT PRIMARY KEY, v TEXT NOT NULL)',
    );
  });
  tearDown(() => db.close());

  test(
    'key loss fails closed and a new installation retains one key',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = SecureStorage();
      await expectLater(storage.databaseKey(exists: true), throwsStateError);
      final first = await storage.databaseKey(exists: false);
      expect(first.length, 44);
      expect(await storage.databaseKey(exists: true), first);
    },
  );
  test(
    'upgrade keeps only UI preferences and preserves outbox across restart',
    () async {
      const key = 'chatQueue.v1:origin:alice:fixture';
      SharedPreferences.setMockInitialValues({
        'theme_mode': 'dark',
        key: 'pending',
        'auth_token': 'legacy',
        'cached_user': '{"id":"alice","idToken":"legacy"}',
      });
      final ui = await SharedPreferences.getInstance();
      final prefs = await PrivatePreferences.load(ui, db);
      expect(ui.getKeys(), {'theme_mode'});
      expect(prefs.getString(key), 'pending');
      expect(prefs.getString('auth_token'), isNull);
      expect(prefs.getString('cached_user'), '{"id":"alice"}');
      await prefs.setString(key, 'sent');
      expect(ui.containsKey(key), false);
      expect((await PrivatePreferences.load(ui, db)).getString(key), 'sent');
      await prefs.remove(key);
      expect((await PrivatePreferences.load(ui, db)).containsKey(key), false);
    },
  );
  test(
    'v2 import is atomic, repeatable and cannot restore deleted rows',
    () async {
      final old = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      addTearDown(old.close);
      for (final database in [old, db]) {
        await database.execute(PrivateAppDatabase.createPersonalLocations);
        await PrivateAppDatabase.migrate(database, 1, 2);
        await database.setVersion(2);
      }
      await old.insert(PrivateAppDatabase.personalLocations, {
        'origin': 'fixture',
        'owner': 'alice',
        'kind': 'pending',
        'body': '{}',
      });
      await old.insert(PrivateAppDatabase.notificationReads, {
        'origin': 'fixture',
        'user_id': 'alice',
        'mutation_key': 'one',
      });
      await PrivateAppDatabase.importLegacy(old, db);
      expect(
        await db.query(PrivateAppDatabase.personalLocations),
        hasLength(1),
      );
      expect(
        await db.query(PrivateAppDatabase.notificationReads),
        hasLength(1),
      );
      await db.delete(PrivateAppDatabase.personalLocations);
      await PrivateAppDatabase.importLegacy(old, db);
      expect(await db.query(PrivateAppDatabase.personalLocations), isEmpty);
    },
  );
}
