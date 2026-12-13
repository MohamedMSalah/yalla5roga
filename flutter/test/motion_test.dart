import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/navigation/app_page_transition.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_nav_layout.dart';
import 'package:yalla_5roga/core/widgets/app_fade_switcher.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/app_pressable.dart';
import 'package:yalla_5roga/core/widgets/navigation/liquid_glass_bottom_nav_bar.dart';
import 'package:yalla_5roga/features/discover/data/models/suggested_place_model.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';

void main() {
  for (final (rtl, reducedMotion, highContrast) in [
    (false, false, false),
    (true, false, false),
    (true, true, true),
  ]) {
    testWidgets(
      'bottom bar expands its selection (RTL: $rtl, reduced motion: $reducedMotion)',
      (tester) async {
        final labels = rtl
            ? ['الرئيسية', 'المجموعات', 'الخروجات', 'استكشف', 'الإعدادات']
            : ['Home', 'Groups', 'Outings', 'Discover', 'Settings'];
        final selected = ValueNotifier(0);
        final viewport = rtl ? const Size(320, 740) : const Size(390, 844);
        const safeBottom = 24.0;
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(selected.dispose);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: rtl ? Brightness.dark : Brightness.light,
              extensions: [rtl ? AppPalette.dark : AppPalette.light],
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: reducedMotion,
                highContrast: highContrast,
                padding: const EdgeInsets.only(bottom: safeBottom),
                textScaler: TextScaler.linear(rtl ? 1.3 : 1.0),
              ),
              child: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: child!,
              ),
            ),
            home: ValueListenableBuilder<int>(
              valueListenable: selected,
              builder: (context, index, _) => AppBottomNavLayout(
                pages: List.filled(5, const ColoredBox(color: Colors.teal)),
                items: [
                  for (final label in labels)
                    AppBottomNavItem(icon: Icons.circle, label: label),
                ],
                currentIndex: index,
                onChanged: (value) => selected.value = value,
              ),
            ),
          ),
        );

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).extendBody,
          isTrue,
        );
        final nav = find.byType(LiquidGlassBottomNavBar);
        final glass = find.descendant(
          of: nav,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is ClipRRect &&
                widget.borderRadius == BorderRadius.circular(36),
          ),
        );
        final bounds = tester.getRect(glass);
        expect(bounds.left, 16);
        expect(bounds.right, viewport.width - 16);
        expect(bounds.bottom, lessThan(viewport.height - safeBottom));
        expect(bounds.height, inInclusiveRange(64, 68));
        final blur = find.descendant(
          of: glass,
          matching: find.byType(BackdropFilter),
        );
        expect(blur, highContrast ? findsNothing : findsOneWidget);

        final home = find.bySemanticsLabel(labels[0]);
        final groups = find.bySemanticsLabel(labels[1]);
        final homeBefore = tester.getRect(home);
        final groupsBefore = tester.getRect(groups);
        expect(homeBefore.width, greaterThan(groupsBefore.width));
        expect(
          homeBefore.center.dx,
          rtl
              ? greaterThan(groupsBefore.center.dx)
              : lessThan(groupsBefore.center.dx),
        );
        expect(find.text(labels[0]), findsOneWidget);
        for (final label in labels.skip(1)) {
          final tab = find.bySemanticsLabel(label);
          expect(tester.getSize(tab).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(tab).height, greaterThanOrEqualTo(48));
          expect(
            tester.getSemantics(tab),
            isSemantics(isSelected: false, hasTapAction: true),
          );
          expect(find.text(label), findsNothing);
        }

        await tester.tap(groups);
        await tester.pump();
        expect(selected.value, 1);
        if (!reducedMotion) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.getSize(groups).width, greaterThan(groupsBefore.width));
          expect(tester.getSize(home).width, lessThan(homeBefore.width));
          await tester.pumpAndSettle();
        }
        expect(
          tester.getSize(groups).width,
          greaterThan(tester.getSize(home).width),
        );
        expect(
          tester.getSemantics(groups),
          isSemantics(isSelected: true, hasTapAction: true),
        );
        expect(find.text(labels[0]), findsNothing);
        expect(find.text(labels[1]), findsOneWidget);
        expect(tester.getRect(glass), bounds);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('bottom bar updates its glass through a live theme switch', (
    tester,
  ) async {
    final mode = ValueNotifier(ThemeMode.light);
    addTearDown(mode.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: mode,
        builder: (context, themeMode, _) => MaterialApp(
          theme: ThemeData.light().copyWith(extensions: [AppPalette.light]),
          darkTheme: ThemeData.dark().copyWith(extensions: [AppPalette.dark]),
          themeMode: themeMode,
          themeAnimationDuration: const Duration(milliseconds: 380),
          home: Scaffold(
            bottomNavigationBar: LiquidGlassBottomNavBar(
              currentIndex: 1,
              items: const [
                AppBottomNavItem(icon: Icons.home, label: 'Home'),
                AppBottomNavItem(icon: Icons.groups, label: 'Groups'),
              ],
              onChanged: (_) => fail('Changing theme must preserve selection'),
            ),
          ),
        ),
      ),
    );

    BackdropFilter glass() => tester.widget(find.byType(BackdropFilter));
    double luminance() {
      final decoration =
          (glass().child! as DecoratedBox).decoration as BoxDecoration;
      final fill = (decoration.gradient! as LinearGradient).colors.last;
      return fill.computeLuminance();
    }

    final light = luminance();
    final lightFilter = glass().filter;
    mode.value = ThemeMode.dark;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 190));
    final midway = luminance();
    final midwayFilter = glass().filter;
    expect(find.text('Groups'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(midway, lessThan(light));
    expect(luminance(), lessThan(midway));
    expect(midwayFilter, isNot(lightFilter));
    expect(glass().filter, isNot(midwayFilter));
    expect(find.text('Groups'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  group('HeroTags', () {
    test('same item on different surfaces never collides', () {
      final tags = {
        HeroTags.outingCover('featured', 'o1'),
        HeroTags.outingCover('home', 'o1'),
        HeroTags.outingCover('outings', 'o1'),
        HeroTags.outingCover('group', 'o1'),
        HeroTags.placeCover('home-featured', 'o1'),
        HeroTags.placeCover('home-nearby', 'o1'),
        HeroTags.placeCover('outings-featured', 'o1'),
        HeroTags.placeCover('discover-featured', 'o1'),
        HeroTags.placeCover('discover-nearby', 'o1'),
        HeroTags.groupCover('o1'),
      };
      expect(tags.length, 10);
    });

    test('empty ids from a live API stub do not produce a tag', () {
      expect(HeroTags.outingCover('home', ''), isNull);
      expect(HeroTags.outingCover('home', '   '), isNull);
      expect(HeroTags.placeCover('', 'p1'), isNull);
      expect(HeroTags.groupCover(''), isNull);
    });
  });

  group('AppHero', () {
    testWidgets('renders no Hero when tag is null', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AppHero(
            tag: null,
            radius: 12,
            child: SizedBox.square(dimension: 40),
          ),
        ),
      );
      expect(find.byType(Hero), findsNothing);
      expect(find.byType(ClipRRect), findsOneWidget);
    });

    testWidgets('renders no Hero when the artwork URL is empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AppHero(
            tag: 'cover',
            url: '',
            radius: 12,
            child: SizedBox.square(dimension: 40),
          ),
        ),
      );
      expect(find.byType(Hero), findsNothing);
    });

    testWidgets('renders no Hero when motion is reduced', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const AppHero(
              tag: 'x',
              radius: 12,
              child: SizedBox.square(dimension: 40),
            ),
          ),
        ),
      );
      expect(find.byType(Hero), findsNothing);
    });

    testWidgets('flies between routes and lands without errors', (
      tester,
    ) async {
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          home: const Scaffold(
            body: AppHero(
              tag: 'cover',
              radius: 12,
              child: SizedBox.square(
                dimension: 48,
                child: ColoredBox(color: Colors.red),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(Hero), findsOneWidget);

      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            body: AppHero(
              tag: 'cover',
              radius: 24,
              child: SizedBox(
                width: 300,
                height: 200,
                child: ColoredBox(color: Colors.red),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      navKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(Hero), findsOneWidget);
    });
  });

  group('DiscoverPlaceDetailsPage.heroGallery', () {
    test('the card cover retains its verified photo credit in the gallery', () {
      final place = SuggestedPlaceModel.fromJson({
        'id': 'p1',
        'cover_image_url': 'https://upload.wikimedia.org/photo.jpg',
        'place_images': [
          {
            'image_url': 'https://upload.wikimedia.org/photo.jpg',
            'credit': {
              'attribution': 'Marsupium',
              'license': 'CC BY 4.0',
              'license_url': 'https://creativecommons.org/licenses/by/4.0/',
              'source_url': 'https://commons.wikimedia.org/wiki/File:Photo.jpg',
            },
          },
        ],
      });
      final gallery = DiscoverPlaceDetailsPage.heroGallery(place: place);
      expect(
        gallery.gallery[gallery.coverIndex].credit?.attribution,
        'Marsupium',
      );
      expect(gallery.gallery[gallery.coverIndex].credit?.license, 'CC BY 4.0');
    });

    SuggestedPlace place({
      required String cover,
      List<String> images = const [],
    }) {
      return SuggestedPlace(
        id: 'p1',
        name: 'Lotus',
        area: 'Palm',
        vibe: OutingVibe.food,
        coverImageUrl: cover,
        images: [for (final url in images) DiscoverPlaceImage(imageUrl: url)],
      );
    }

    test('matching cover stays at its gallery index', () {
      final laidOut = DiscoverPlaceDetailsPage.heroGallery(
        place: place(cover: 'cover.jpg', images: ['cover.jpg', 'menu.jpg']),
      );
      expect(laidOut.coverIndex, 0);
      expect(laidOut.gallery.length, 2);
    });

    test('live-API gallery that omits the card cover prepends it', () {
      final laidOut = DiscoverPlaceDetailsPage.heroGallery(
        place: place(cover: 'thumb.jpg', images: ['wide.jpg', 'menu.jpg']),
        tappedCoverUrl: 'thumb.jpg',
      );
      expect(laidOut.coverIndex, 0);
      expect(laidOut.gallery.first.imageUrl, 'thumb.jpg');
      expect(laidOut.gallery.length, 3);
    });

    test('empty cover skips the Hero slot', () {
      final laidOut = DiscoverPlaceDetailsPage.heroGallery(
        place: place(cover: '', images: ['wide.jpg']),
        tappedCoverUrl: '',
      );
      expect(laidOut.coverIndex, -1);
    });
  });

  group('AppBottomNavLayout.swapDirection', () {
    test('higher index enters from the end side', () {
      expect(
        AppBottomNavLayout.swapDirection(
          from: 0,
          to: 1,
          textDirection: TextDirection.ltr,
        ),
        1,
      );
      expect(
        AppBottomNavLayout.swapDirection(
          from: 0,
          to: 1,
          textDirection: TextDirection.rtl,
        ),
        -1,
      );
    });

    test('lower index enters from the start side', () {
      expect(
        AppBottomNavLayout.swapDirection(
          from: 2,
          to: 0,
          textDirection: TextDirection.ltr,
        ),
        -1,
      );
      expect(
        AppBottomNavLayout.swapDirection(
          from: 2,
          to: 0,
          textDirection: TextDirection.rtl,
        ),
        1,
      );
    });
  });

  group('AppPageTransition', () {
    Widget host(TextDirection direction, AnimationController controller) {
      return Directionality(
        textDirection: direction,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Builder(
            builder: (context) => AppPageTransition().buildTransition(
              context,
              null,
              null,
              controller,
              const AlwaysStoppedAnimation(0),
              const SizedBox.expand(),
            ),
          ),
        ),
      );
    }

    testWidgets('incoming page enters from the end side', (tester) async {
      final controller = AnimationController(
        vsync: tester,
        duration: AppMotion.emphasis,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(host(TextDirection.ltr, controller));
      var enter = tester
          .widgetList<SlideTransition>(find.byType(SlideTransition))
          .last;
      expect(enter.position.value.dx, greaterThan(0));

      await tester.pumpWidget(host(TextDirection.rtl, controller));
      enter = tester
          .widgetList<SlideTransition>(find.byType(SlideTransition))
          .last;
      expect(enter.position.value.dx, lessThan(0));
    });

    testWidgets('survives a full push-pop without ticker leaks', (
      tester,
    ) async {
      final controller = AnimationController(
        vsync: tester,
        duration: AppMotion.emphasis,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(host(TextDirection.ltr, controller));
      controller.forward();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      controller.reverse();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('is a no-op when motion is reduced', (tester) async {
      final controller = AnimationController(vsync: tester);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) => AppPageTransition().buildTransition(
                context,
                null,
                null,
                controller,
                const AlwaysStoppedAnimation(0),
                const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(SlideTransition), findsNothing);
      expect(find.byType(FadeTransition), findsNothing);
    });
  });

  group('AppFadeSwitcher', () {
    testWidgets('skips transitions when motion is reduced', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: AppFadeSwitcher(child: Text('a', key: ValueKey('a'))),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(AppFadeSwitcher),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    });

    testWidgets('crossfades only when the key changes', (tester) async {
      Future<void> pump(String text, String key) {
        return tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.ltr,
              child: AppFadeSwitcher(child: Text(text, key: ValueKey(key))),
            ),
          ),
        );
      }

      await pump('a', 'k');
      await tester.pumpAndSettle();
      // Same key, new content: no outgoing child is kept around.
      await pump('b', 'k');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('a'), findsNothing);
      expect(find.text('b'), findsOneWidget);

      // New key: both states coexist mid-transition.
      await pump('c', 'k2');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('b'), findsOneWidget);
      expect(find.text('c'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('b'), findsNothing);
    });
  });

  group('AppPressable', () {
    testWidgets('scales down while pressed and restores on release', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: AppPressable(
              onTap: () => taps++,
              child: const SizedBox.square(dimension: 80),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AppPressable)),
      );
      await tester.pump(AppMotion.press);
      final pressed = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(pressed.scale, AppMotion.pressScale);

      await gesture.up();
      await tester.pumpAndSettle();
      final released = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(released.scale, 1);
      expect(taps, 1);
    });
  });
}
