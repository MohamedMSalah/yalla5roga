import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/widgets/animated_icon_switch.dart';

void main() {
  testWidgets('animates the thumb and glyph in RTL on keyboard activation', (
    tester,
  ) async {
    final haptics = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    var value = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Center(
              child: StatefulBuilder(
                builder: (context, setState) => AnimatedIconSwitch(
                  value: value,
                  semanticLabel: 'Notifications',
                  activeIcon: Icons.notifications_active_rounded,
                  inactiveIcon: Icons.notifications_off_rounded,
                  onChanged: (next) => setState(() => value = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final control = find.byType(AnimatedIconSwitch);
    final onIcon = find.byIcon(Icons.notifications_active_rounded);
    final offIcon = find.byIcon(Icons.notifications_off_rounded);
    final track = find.descendant(
      of: control,
      matching: find.byWidgetPredicate(
        (widget) => widget is Container && widget.child is AnimatedAlign,
      ),
    );
    Color trackColor() =>
        (tester.widget<Container>(track).decoration! as BoxDecoration).color!;
    final colors = Theme.of(tester.element(control)).colorScheme;
    final center = tester.getCenter(control).dx;
    final offX = tester.getCenter(offIcon).dx;
    final initially = tester.getSemantics(control).getSemanticsData();
    expect(tester.getSize(control), const Size(64, 48));
    expect(initially.label, 'Notifications');
    expect(initially.flagsCollection.isToggled, Tristate.isFalse);
    expect(initially.hasAction(SemanticsAction.tap), isTrue);
    expect(offX, greaterThan(center));
    expect(trackColor(), colors.surfaceContainerHighest);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump(AppMotion.standard ~/ 2);

    expect(value, isTrue);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
    expect(offIcon, findsOneWidget);
    expect(onIcon, findsOneWidget);
    expect(tester.getCenter(onIcon).dx, closeTo(center, 1));
    expect(
      trackColor(),
      isNot(anyOf(colors.surfaceContainerHighest, colors.primary)),
    );
    expect(
      tester.getSemantics(control).getSemanticsData().flagsCollection.isToggled,
      Tristate.isTrue,
    );

    await tester.pump(AppMotion.standard ~/ 2);
    expect(tester.getCenter(onIcon).dx, lessThan(center));
    expect(trackColor(), colors.primary);
    await tester.pumpAndSettle();
    expect(offIcon, findsNothing);
  });

  testWidgets('keeps an unresolved value neutral and honors reduced motion', (
    tester,
  ) async {
    var interactionCount = 0;

    Future<void> showSwitch(bool? value) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(3),
            ),
            child: Center(
              child: AnimatedIconSwitch(
                value: value,
                semanticLabel: 'Language',
                semanticValue: value == null ? 'Loading preferences' : 'Arabic',
                activeLabel: 'ع',
                inactiveLabel: 'EN',
                onChanged: (_) => interactionCount++,
              ),
            ),
          ),
        ),
      ),
    );

    await showSwitch(null);
    final control = find.byType(AnimatedIconSwitch);
    final pending = tester.getSemantics(control).getSemanticsData();
    expect(pending.value, 'Loading preferences');
    expect(pending.flagsCollection.isToggled, Tristate.none);
    expect(pending.hasAction(SemanticsAction.tap), isFalse);
    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    await tester.tap(control);
    expect(interactionCount, 0);

    await showSwitch(true);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(find.text('ع'), findsOneWidget);
    expect(
      tester.getCenter(find.text('ع')).dx,
      greaterThan(tester.getCenter(control).dx),
    );
    expect(tester.takeException(), isNull);
  });
}
