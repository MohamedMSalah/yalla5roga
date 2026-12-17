import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';
import 'package:yalla_5roga/core/di/startup_task.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/splash/presentation/widgets/startup_shell.dart';

class _AndroidDatabase extends Fake implements Database {
  bool encrypted = true;
  int secure = 1;
  bool memory = false;
  bool queried = false;

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    switch (sql) {
      case 'PRAGMA cipher_version':
        return encrypted
            ? [
                {'cipher_version': '4'},
              ]
            : [];
      case 'PRAGMA secure_delete = ON':
        queried = true;
        return [
          {'secure_delete': secure},
        ];
      case 'PRAGMA temp_store':
        return [
          {'temp_store': memory ? 2 : 0},
        ];
      default:
        throw UnsupportedError(sql);
    }
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    if (sql != 'PRAGMA temp_store = MEMORY') {
      throw StateError('Queries require rawQuery');
    }
    memory = true;
  }
}

void main() {
  test('Android configuration consumes the secure_delete result and checks memory storage', () async {
    final db = _AndroidDatabase();
    await PrivateAppDatabase.configure(db);
    expect(db.queried, isTrue);
    expect(db.memory, isTrue);
    db.secure = 0;
    await expectLater(PrivateAppDatabase.configure(db), throwsStateError);
    db.secure = 1;
    db.encrypted = false;
    await expectLater(PrivateAppDatabase.configure(db), throwsStateError);
  });

  test(
    'timeout and rapid retry share pending work and reuse late success',
    () async {
      final task = StartupTask<int>();
      var calls = 0;
      final pending = Completer<int>();
      Future<int> start() {
        calls++;
        return pending.future;
      }

      await expectLater(
        task.run(start, Duration.zero),
        throwsA(isA<TimeoutException>()),
      );
      final retries = List.generate(
        3,
        (_) => task.run(start, const Duration(seconds: 2)),
      );
      pending.complete(7);
      expect(await Future.wait(retries), [7, 7, 7]);
      expect(await task.run(start, const Duration(seconds: 2)), 7);
      expect(calls, 1);
    },
  );

  test('real failure permits a new initialization', () async {
    final task = StartupTask<int>();
    const budget = Duration(seconds: 1);
    await expectLater(
      task.run(() async => throw StateError('fixture'), budget),
      throwsStateError,
    );
    expect(await task.run(() async => 1, budget), 1);
  });

  for (final language in ['en', 'ar']) {
    testWidgets('protected storage retry in $language', (tester) async {
      final locale = Locale(language);
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      var retries = 0;
      await tester.pumpWidget(
        StartupShell(
          failure: StartupFailureKind.storage,
          onRetry: () => retries++,
          onSplashComplete: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(L10n(locale).startupStorageMessage), findsOneWidget);
      await tester.tap(find.text(L10n(locale).retry));
      expect(retries, 1);
    });
  }
}
