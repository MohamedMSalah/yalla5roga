import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';
import 'package:yalla_5roga/core/cache/private_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/security/secure_storage.dart';
import 'package:yalla_5roga/features/auth/data/datasources/auth_local_datasource.dart';
import 'package:yalla_5roga/features/auth/data/models/user_model.dart';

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

  test('interrupted legacy configure preserves empty files and refuses unknown data', () async {
    final old = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(old.close);
    expect(await PrivateAppDatabase.importLegacy(old, db), isFalse);
    await old.execute('CREATE TABLE android_metadata (locale TEXT)');
    expect(await PrivateAppDatabase.importLegacy(old, db), isFalse);
    await old.execute('CREATE TABLE unknown_cache (v TEXT)');
    await old.insert('unknown_cache', {'v': 'pending'});
    await expectLater(
      PrivateAppDatabase.importLegacy(old, db),
      throwsStateError,
    );
    expect((await old.query('unknown_cache')).single['v'], 'pending');
    expect(await db.query('private_kv'), isEmpty);
    await old.setVersion(PrivateAppDatabase.version + 1);
    await expectLater(
      PrivateAppDatabase.importLegacy(old, db),
      throwsStateError,
    );
  });

  test('a malformed saved key is never replaced even without a file', () async {
    FlutterSecureStorage.setMockInitialValues({
      'private_database.v1': 'broken',
    });
    const storage = SecureStorage();
    await expectLater(storage.databaseKey(exists: false), throwsStateError);
    expect(
      await const FlutterSecureStorage().read(key: 'private_database.v1'),
      'broken',
    );
  });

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

  test(
    'auth token key rejects writes but permits cleanup via remove and auth local datasource',
    () async {
      SharedPreferences.setMockInitialValues({});
      await db.insert('private_kv', {
        'k': 'prefs:${AppConstants.tokenKey}',
        'v': '"stray"',
      });
      final ui = await SharedPreferences.getInstance();
      final prefs = await PrivatePreferences.load(ui, db);

      await expectLater(
        prefs.setString(AppConstants.tokenKey, 'legacy'),
        throwsStateError,
      );
      expect(await prefs.remove(AppConstants.tokenKey), isTrue);
      expect(prefs.containsKey(AppConstants.tokenKey), isFalse);
      expect(
        await db.query(
          'private_kv',
          where: 'k = ?',
          whereArgs: ['prefs:${AppConstants.tokenKey}'],
        ),
        isEmpty,
      );

      final local = AuthLocalDataSourceImpl(prefs);
      await local.cacheUser(
        const UserModel(id: 'alice', name: 'Alice', phone: '+201000000000'),
      );
      expect(prefs.containsKey(AppConstants.tokenKey), isFalse);
      await local.clear();
      expect(prefs.containsKey(AppConstants.tokenKey), isFalse);
    },
  );
}
