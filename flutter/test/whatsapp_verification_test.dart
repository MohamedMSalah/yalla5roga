import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';

class _Api extends Fake implements AuthRepository {
  final calls = <String>[];
  String state = 'PENDING';
  String phoneShareRequest = 'UNAVAILABLE';
  @override
  Future<Map<String, dynamic>> whatsapp(
    String action,
    Map<String, dynamic> body,
  ) async {
    calls.add(action);
    expect(body, {'id': 'fixture', 'credential': 'private'});
    return {
      'state': state,
      'phoneRequired': state == 'PENDING',
      'phoneShareRequest': phoneShareRequest,
    };
  }
}

void main() {
  testWidgets(
    'restored WhatsApp session pauses polling and returns only the original private proof',
    (tester) async {
      const phone = '+201001234567';
      FlutterSecureStorage.setMockInitialValues({
        'wa.pending.signup': jsonEncode({
          'id': 'fixture',
          'credential': 'private',
          'phone': phone,
          'owner': null,
          'expiresAt': DateTime.now()
              .add(const Duration(minutes: 4))
              .toIso8601String(),
          'link': 'https://wa.me/201094096834?text=fixture',
        }),
      });
      final api = _Api();
      String? proof;
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AuthProvider(repository: api),
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    proof = await verifyWhatsApp(context, phone, 'signup');
                  },
                  child: const Text('Start'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Start'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.calls, ['/status']);
      expect(find.text('Open Yalla 5roga chat'), findsOneWidget);
      expect(find.text('Resend verification message'), findsOneWidget);
      expect(find.text('Start a new request'), findsOneWidget);
      expect(find.textContaining('WhatsApp hid your number'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(api.calls, ['/status']);
      api.phoneShareRequest = 'ACCEPTED';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(api.calls, ['/status', '/status']);
      expect(find.textContaining('tap Share Contact Info'), findsOneWidget);
      expect(find.text('Start a new request'), findsNothing);
      api.state = 'VERIFIED';
      await tester.tap(find.text('Check Verification'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(proof, 'fixture.private');
      expect(api.calls, ['/status', '/status', '/status']);
      expect(
        await const FlutterSecureStorage().read(key: 'wa.pending.signup'),
        isNull,
      );
    },
  );
}
