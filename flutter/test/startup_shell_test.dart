import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/splash/presentation/widgets/startup_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the bundled routing splash decodes as a portrait animation', () async {
    final bytes = await rootBundle.load(AssetConstants.splashRouting);
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    addTearDown(codec.dispose);
    expect(codec.frameCount, 19);
    final first = await codec.getNextFrame();
    addTearDown(first.image.dispose);
    expect(first.image.width, 720);
    expect(first.image.height, 1280);
    expect(first.duration, greaterThan(Duration.zero));
  });

  testWidgets('the splash contains its artwork and allows a bounded handoff', (
    tester,
  ) async {
    var handoffs = 0;
    await tester.pumpWidget(
      StartupShell(
        failure: null,
        onRetry: null,
        onSplashComplete: () => handoffs++,
      ),
    );
    await tester.pump();

    final artwork = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage(AssetConstants.splashRouting),
      ),
    );
    expect(artwork.fit, BoxFit.contain);
    await tester.pump(const Duration(seconds: 1));
    expect(handoffs, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(handoffs, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(handoffs, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reduced motion releases the handoff without waiting', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    var handoffs = 0;
    await tester.pumpWidget(
      StartupShell(
        failure: null,
        onRetry: null,
        onSplashComplete: () => handoffs++,
      ),
    );
    await tester.pump();
    expect(handoffs, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a startup error replaces the splash with a retry action', (
    tester,
  ) async {
    tester.platformDispatcher.localeTestValue = const Locale('en');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    const l10n = L10n(Locale('en'));

    var retries = 0;
    await tester.pumpWidget(
      StartupShell(
        failure: StartupFailureKind.timeout,
        onRetry: () => retries++,
        onSplashComplete: () => fail('the splash should not be active'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.startupTimeoutMessage), findsOneWidget);
    await tester.tap(find.text(l10n.retry));
    expect(retries, 1);
  });
}
