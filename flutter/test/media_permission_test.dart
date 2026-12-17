import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/widgets/image_source_sheet.dart';

class _DeniedPicker extends Fake implements ImagePicker {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #pickImage) {
      final camera = invocation.namedArguments[#source] == ImageSource.camera;
      throw PlatformException(
        code: camera ? 'camera_access_denied' : 'photo_access_denied',
      );
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  testWidgets(
    'blocked media has settings and cancel actions without an upload',
    (tester) async {
      addTearDown(Get.reset);
      const l = L10n(Locale('en'));
      const channel = MethodChannel('flutter.baseflow.com/geolocator');
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const Scaffold(),
        ),
      );
      await tester.pumpAndSettle();
      for (final camera in [false, true]) {
        final selection = ImageSourceSheet.pick(
          title: 'Test',
          picker: _DeniedPicker(),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(camera ? l.takePhoto : l.chooseFromGallery));
        await tester.pumpAndSettle();
        expect(
          find.text(
            camera ? l.cameraPermissionNeeded : l.photoPermissionNeeded,
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(camera ? l.openAppSettings : l.notNow));
        await tester.pumpAndSettle();
        expect(await selection, isNull);
        expect(calls, camera ? ['openAppSettings'] : isEmpty);
      }
    },
  );
}
