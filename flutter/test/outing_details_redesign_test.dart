import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/domain/entities/outing_chat_read_result.dart';
import 'package:yalla_5roga/features/chat/domain/repositories/outing_chat_repository.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/location_travel_notification_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notification_preferences_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/pages/notification_settings_page.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/preparation_time_selector.dart';
import 'package:yalla_5roga/features/outings/domain/entities/group_place_suggestion.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_arrival.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_vote.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/outings_repository.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/saved_outings_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outing_arrival_service.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/about_outing_card.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_chat_bar.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_app_bar.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_section.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_overview.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_participants_row.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_place_gallery.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/route_preview/presentation/pages/route_preview_page.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/external_navigation_action.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_locations_repository.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/effective_starting_location_card.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';

const _uid = 'user-1';
const _otherUid = 'user-2';
const _groupId = 'group-1';
const _en = L10n(Locale('en'));
const _ar = L10n(Locale('ar'));

Outing _makeOuting({
  String id = 'outing-1',
  String title = 'Weekend Dinner With All Friends In Zamalek',
  OutingStatus status = OutingStatus.confirmed,
  String? createdById = _uid,
  DateTime? scheduledAt,
  PlaceLocation? location = const PlaceLocation(
    name: 'Nile Terrace Cafe',
    placeId: 'place-123',
    address: '15 Hassan Sabry St, Zamalek',
    area: 'Zamalek',
    latitude: 30.0626,
    longitude: 31.2197,
  ),
  List<Place> votePlaces = const [],
}) {
  return Outing(
    id: id,
    image: '',
    title: title,
    meta: 'Zamalek',
    date: 'Friday, Dec 26',
    time: '8:00 PM',
    groupId: _groupId,
    createdById: createdById,
    status: status,
    scheduledAt: scheduledAt ?? DateTime.now().add(const Duration(days: 2)),
    location: location,
    votePlaces: votePlaces,
  );
}

void main() {
  testWidgets(
    'App bar shows Outing Details title, hides outing title, and aligns uniform action buttons',
    (tester) async {
      final outing = _makeOuting(title: 'Very Specific Secret Outing Title');
      final outings = await _pumpEventPage(tester, outing: outing, viewerId: _uid);

      expect(find.text(_en.outingDetailsTitle), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(OutingInfoAppBar),
          matching: find.text(outing.title),
        ),
        findsNothing,
      );
      expect(find.text(outing.title), findsOneWidget);

      // Verify Back, Bookmark, and More options all have >= 48dp touch targets.
      final backTarget = tester.getSize(
        find.byTooltip(MaterialLocalizations.of(tester.element(find.byType(OutingInfoAppBar))).backButtonTooltip),
      );
      final bookmarkTarget = tester.getSize(
        find.byTooltip(_en.saveOutingAction),
      );
      final moreTarget = tester.getSize(
        find.byTooltip(_en.outingActionsLabel),
      );
      expect(backTarget.width, greaterThanOrEqualTo(48));
      expect(backTarget.height, greaterThanOrEqualTo(48));
      expect(bookmarkTarget, equals(backTarget));
      expect(moreTarget, equals(backTarget));

      // Bookmark toggles and updates tooltip state.
      await tester.tap(find.byTooltip(_en.saveOutingAction));
      await tester.pumpAndSettle();
      expect(find.byTooltip(_en.unsaveOutingAction), findsOneWidget);

      await _flushTestTimers(tester, outings);
    },
  );

  testWidgets(
    'Overview removes banner, Destination shows equal buttons, RSVP updates, and Chat bar is persistent',
    (tester) async {
      final outing = _makeOuting(createdById: _otherUid);
      final repo = _FakeOutingsRepo(
        outing,
        attendance: {
          _uid: AttendanceStatus.unset,
          _otherUid: AttendanceStatus.going,
        },
      );
      final chatRepo = _FakeChatRepo(unreadCount: 3);

      final outings = await _pumpEventPage(
        tester,
        outing: outing,
        viewerId: _uid,
        outingsRepo: repo,
        chatRepo: chatRepo,
      );

      // Non-owner does not see the More options menu.
      expect(find.byTooltip(_en.outingActionsLabel), findsNothing);

      // No oversized gallery banner inside EventPage.
      expect(find.byType(OutingPlaceGallery), findsNothing);
      // No starting point or departure reminder cards.
      expect(find.byType(StartingLocationEditor), findsNothing);
      expect(find.byType(EffectiveStartingLocationCard), findsNothing);
      expect(find.text(_en.departureReminders), findsNothing);
      // No empty "About this outing" card.
      expect(find.text(_en.noGroupBio), findsNothing);
      expect(find.byType(AboutOutingCard), findsNothing);
      // No separate Place details or My route preview quick actions.
      expect(find.text(_en.discoverPlaceDetails), findsNothing);
      expect(find.text(_en.routePreviewTitle), findsNothing);

      // Overview card present with date+time, group, participant count.
      expect(find.byType(OutingOverview), findsOneWidget);
      expect(
        find.text('${outing.localizedDate(_en)} · ${outing.localizedTime(_en)}'),
        findsOneWidget,
      );
      expect(find.text('Cairo Weekend Squad'), findsOneWidget);
      expect(find.text(_en.outingParticipantsCount(2)), findsOneWidget);

      // Destination card with View Map and Directions buttons of equal height & width.
      expect(find.byType(OutingLocationSection), findsOneWidget);
      expect(find.text('Nile Terrace Cafe'), findsOneWidget);
      expect(find.text('15 Hassan Sabry St, Zamalek'), findsOneWidget);
      final viewMapSize = tester.getSize(
        find.widgetWithText(OutlinedButton, _en.outingViewMap),
      );
      final directionsSize = tester.getSize(
        find.widgetWithText(FilledButton, _en.outingDirections),
      );
      expect(viewMapSize.height, greaterThanOrEqualTo(48));
      expect(directionsSize.height, equals(viewMapSize.height));
      expect((directionsSize.width - viewMapSize.width).abs(), lessThanOrEqualTo(1));

      // RSVP options: equal size buttons, tap "I'm in" and verify repository call.
      final imInSize = tester.getSize(find.text(_en.imIn).first);
      final maybeSize = tester.getSize(find.text(_en.maybe).first);
      final notInSize = tester.getSize(find.text(_en.notIn).first);
      expect(imInSize.height, equals(maybeSize.height));
      expect(imInSize.height, equals(notInSize.height));
      final imIn = find.text(_en.imIn).first;
      await tester.ensureVisible(imIn);
      await tester.tap(imIn);
      await tester.pumpAndSettle();
      expect(repo.lastSetAttendance, AttendanceStatus.going);

      // Arrival tracking explains upcoming restriction.
      expect(find.text(_en.arrivalStartsAtOutingTime), findsOneWidget);

      // Participants row visible and clickable -> opens OutingGoingSheet.
      expect(find.byType(OutingParticipantsRow), findsOneWidget);
      final participantsRow = find.byType(OutingParticipantsRow);
      await tester.ensureVisible(participantsRow);
      await tester.tap(participantsRow);
      await tester.pumpAndSettle();
      expect(find.text(_en.goingCount(2)), findsOneWidget);
      Navigator.of(tester.element(find.text(_en.goingCount(2)))).pop();
      await tester.pumpAndSettle();

      // Persistent bottom chat bar anchored in Scaffold.bottomNavigationBar.
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.bottomNavigationBar, isA<OutingChatBar>());
      expect(find.byType(OutingChatBar), findsOneWidget);
      final chatBarSize = tester.getSize(find.byType(OutingChatBar));
      expect(chatBarSize.height, greaterThanOrEqualTo(56));
      await _flushTestTimers(tester, outings);
    },
  );

  testWidgets(
    'Unified Directions opens RoutePreviewPage with StartingLocationEditor and external fallback on failure',
    (tester) async {
      final outing = _makeOuting();
      final outings = await _pumpEventPage(
        tester,
        outing: outing,
        viewerId: _uid,
        routePreviewRepo: _FailingRoutePreviewRepo(),
      );

      final directionsBtn = find.widgetWithText(
        FilledButton,
        _en.outingDirections,
      );
      await tester.ensureVisible(directionsBtn);
      await tester.tap(directionsBtn);
      await tester.pumpAndSettle();

      expect(find.byType(RoutePreviewPage), findsOneWidget);
      // Even when route preview fails, ExternalNavigationAction and StartingLocationEditor remain available.
      expect(find.byType(ExternalNavigationAction), findsOneWidget);
      expect(find.byType(StartingLocationEditor), findsOneWidget);
      await _flushTestTimers(tester, outings);
    },
  );

  testWidgets('AboutOutingCard hides when empty and renders when non-empty', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(const Locale('en')),
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const Scaffold(body: AboutOutingCard(description: '   ')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_en.outingAboutTitle), findsNothing);
    expect(find.text(_en.noGroupBio), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(const Locale('en')),
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const Scaffold(
          body: AboutOutingCard(description: 'Bring jackets for the terrace.'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_en.outingAboutTitle), findsOneWidget);
    expect(find.text('Bring jackets for the terrace.'), findsOneWidget);
  });

  testWidgets(
    'Outing Details renders without overflow in Arabic RTL, dark theme, narrow width, and 1.6x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final outing = _makeOuting(
        title: 'خروجة طويلة جداً مع جميع الأصدقاء في وسط البلد والزمالك',
      );
      final outings = await _pumpEventPage(
        tester,
        outing: outing,
        viewerId: _uid,
        locale: const Locale('ar'),
        dark: true,
        textScale: 1.6,
      );

      expect(find.text(_ar.outingDetailsTitle), findsOneWidget);
      expect(find.text(_ar.outingViewMap), findsOneWidget);
      expect(find.text(_ar.outingDirections), findsOneWidget);
      expect(find.byType(OutingChatBar), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _flushTestTimers(tester, outings);
    },
  );

  testWidgets(
    'Destination card hides chevron without placeId and voting arrivals explain venue requirement',
    (tester) async {
      final outing = _makeOuting(
        status: OutingStatus.voting,
        location: const PlaceLocation(
          name: 'Custom Meetup Spot',
          area: 'Maadi',
        ),
      );
      final outings = await _pumpEventPage(
        tester,
        outing: outing,
        viewerId: _uid,
      );
      expect(find.text(_en.arrivalNeedsVenue), findsOneWidget);
      await _flushTestTimers(tester, outings);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(const Locale('en')),
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) {
            Responsive.init(context);
            return child!;
          },
          home: Scaffold(
            body: OutingLocationSection(
              location: const PlaceLocation(
                name: 'No Place ID Venue',
                area: 'Heliopolis',
              ),
              canView: (_) => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Place ID Venue'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    },
  );

  testWidgets('OutingChatBar displays unread badge when unread count > 0', (
    tester,
  ) async {
    final outing = _makeOuting();
    final chat = OutingChatProvider(repository: _FakeChatRepo(unreadCount: 5));
    addTearDown(chat.dispose);
    await chat.markRead(outing.id);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: chat,
        child: MaterialApp(
          theme: AppTheme.light(const Locale('en')),
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) {
            Responsive.init(context);
            return child!;
          },
          home: Scaffold(
            bottomNavigationBar: OutingChatBar(outing: outing, onTap: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5'), findsOneWidget);
    expect(find.text(_en.outingUnreadMessages(5)), findsOneWidget);
  });

  testWidgets('OutingOverview renders all outing statuses cleanly', (
    tester,
  ) async {
    final groups = GroupsProvider(
      repository: _FakeGroupsRepo(),
      shell: ShellProvider(),
    );
    addTearDown(groups.dispose);
    await groups.loadGroups(forceRefresh: true);

    for (final status in OutingStatus.values) {
      final outing = _makeOuting(status: status);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: groups,
          child: MaterialApp(
            theme: AppTheme.light(const Locale('en')),
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) {
              Responsive.init(context);
              return child!;
            },
            home: Scaffold(
              body: OutingOverview(
                outing: outing,
                tied: false,
                participantCount: 4,
                canOpenGroup: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(outing.title), findsOneWidget);
    }

    // Verify tied voting status badge.
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: groups,
        child: MaterialApp(
          theme: AppTheme.light(const Locale('en')),
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) {
            Responsive.init(context);
            return child!;
          },
          home: Scaffold(
            body: OutingOverview(
              outing: _makeOuting(status: OutingStatus.voting),
              tied: true,
              participantCount: 4,
              canOpenGroup: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_en.outingTieBadge), findsOneWidget);
  });

  testWidgets(
    'NotificationSettingsPage hosts departure reminders switch and preparation selector',
    (tester) async {
      final auth = AuthProvider(repository: _FakeAuthRepo());
      await auth.restoreSession();
      final notifications = NotificationsProvider(
        repository: _FakeNotificationsRepo(),
      );
      notifications.bindAccount(_uid);
      final travelRepo = _FakeTravelRepo();
      addTearDown(auth.dispose);
      addTearDown(notifications.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: notifications),
            Provider<LocationTravelNotificationRepository>.value(
              value: travelRepo,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(const Locale('en')),
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) {
              Responsive.init(context);
              return child!;
            },
            home: const NotificationSettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_en.departureReminders), findsOneWidget);
      expect(find.byType(PreparationTimeSelector), findsNothing);
      await tester.tap(find.bySemanticsLabel(_en.departureReminders));
      await tester.pumpAndSettle();
      expect(travelRepo.current.enabled, isTrue);
      expect(find.byType(PreparationTimeSelector), findsOneWidget);
    },
  );
}

Future<void> _flushTestTimers(
  WidgetTester tester,
  OutingsProvider outings,
) async {
  Get.closeAllSnackbars();
  await tester.pumpAndSettle(const Duration(milliseconds: 300));
  await tester.pumpWidget(const SizedBox.shrink());
  outings.dispose();
  await tester.pump(const Duration(seconds: 3));
}

Future<OutingsProvider> _pumpEventPage(
  WidgetTester tester, {
  required Outing outing,
  required String viewerId,
  _FakeOutingsRepo? outingsRepo,
  _FakeChatRepo? chatRepo,
  RoutePreviewRepository? routePreviewRepo,
  Locale locale = const Locale('en'),
  bool dark = false,
  double textScale = 1.0,
}) async {
  final auth = AuthProvider(repository: _FakeAuthRepo(uid: viewerId));
  await auth.restoreSession();
  final shell = ShellProvider();
  final groups = GroupsProvider(repository: _FakeGroupsRepo(), shell: shell);
  final repo = outingsRepo ?? _FakeOutingsRepo(outing);
  final outings = OutingsProvider(repository: repo);
  final savedOutings = SavedOutingsProvider(
    repository: _FakeSavedOutingsRepo(),
  );
  final discover = DiscoverProvider(repository: _FakeDiscoverRepo());
  final savedLocations = SavedLocationsProvider(
    SavedLocationUseCases(_FakeSavedLocationsRepo()),
    viewerId,
  );
  final chat = OutingChatProvider(repository: chatRepo ?? _FakeChatRepo());
  final sync = _FakeAppSync();
  final arrivals = _FakeArrivalService();

  addTearDown(auth.dispose);
  addTearDown(shell.dispose);
  addTearDown(groups.dispose);
  addTearDown(savedOutings.dispose);
  addTearDown(discover.dispose);
  addTearDown(savedLocations.dispose);
  addTearDown(chat.dispose);
  addTearDown(sync.dispose);

  await groups.loadGroups(forceRefresh: true);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: groups),
        ChangeNotifierProvider.value(value: outings),
        ChangeNotifierProvider.value(value: savedOutings),
        ChangeNotifierProvider.value(value: discover),
        ChangeNotifierProvider.value(value: savedLocations),
        ChangeNotifierProvider.value(value: chat),
        ChangeNotifierProvider<AppSyncProvider>.value(value: sync),
        Provider<OutingArrivalService>.value(value: arrivals),
        Provider<RoutePreviewRepository>.value(
          value: routePreviewRepo ?? _FailingRoutePreviewRepo(),
        ),
        Provider<StartingLocationRepository>.value(
          value: _FakeStartingLocationRepo(),
        ),
      ],
      child: GetMaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ar')],
        theme: dark ? AppTheme.dark(locale) : AppTheme.light(locale),
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) {
          Responsive.init(context);
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          );
        },
        home: EventPage(event: outing),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return outings;
}

class _FakeAppSync extends ChangeNotifier with Fake implements AppSyncProvider {
  @override
  SyncStatus get status => SyncStatus.idle;

  @override
  void retainRealtime(
    Object owner, {
    String? groupId,
    String? outingId,
    bool revalidate = true,
  }) {}

  @override
  void releaseRealtime(Object owner) {}
}

class _FakeAuthRepo extends Fake implements AuthRepository {
  _FakeAuthRepo({this.uid = _uid});
  final String uid;

  @override
  bool get hasFirebaseSession => true;

  @override
  Future<Either<Failure, User>> getCachedUser() async => Right(
    User(
      id: uid,
      name: 'Viewer',
      phone: '',
      locationOnboardingCompleted: true,
    ),
  );
}

class _FakeGroupsRepo extends Fake implements GroupsRepository {
  @override
  Future<Either<Failure, List<Group>>> getGroups({
    bool forceRefresh = false,
  }) async => Right([
    Group(
      id: _groupId,
      name: 'Cairo Weekend Squad',
      outings: 1,
      image: '',
      members: const [
        GroupMember(id: _uid, name: 'Omar', avatar: ''),
        GroupMember(id: _otherUid, name: 'Sara', avatar: ''),
      ],
    ),
  ]);
}

class _FakeOutingsRepo extends Fake implements OutingsRepository {
  _FakeOutingsRepo(
    this._outing, {
    Map<String, AttendanceStatus>? attendance,
  }) : _attendance = Map.of(
         attendance ??
             const {
               _uid: AttendanceStatus.going,
               _otherUid: AttendanceStatus.maybe,
             },
       );

  final Outing _outing;
  final Map<String, AttendanceStatus> _attendance;
  AttendanceStatus? lastSetAttendance;

  OutingSnapshot _snapshot() => OutingSnapshot(
    outings: [_outing],
    suggestions: const <GroupPlaceSuggestion>[],
    votesByOuting: {
      _outing.id: PlaceVote(outingId: _outing.id, options: const []),
    },
    attendanceByOuting: {_outing.id: Map.of(_attendance)},
  );

  @override
  Future<Either<Failure, OutingSnapshot>> refreshLifecycle({
    String? outingId,
    bool forceRefresh = false,
  }) async => Right(_snapshot());

  @override
  Future<Either<Failure, List<GroupMember>>> guests(String id) async =>
      const Right([]);

  @override
  Future<Either<Failure, OutingSnapshot>> setAttendance({
    required String outingId,
    required String memberId,
    required AttendanceStatus status,
  }) async {
    lastSetAttendance = status;
    _attendance[memberId] = status;
    return Right(_snapshot());
  }

  @override
  List<GroupMember> membersForOuting(Outing outing) => const [
    GroupMember(id: _uid, name: 'Omar', avatar: ''),
    GroupMember(id: _otherUid, name: 'Sara', avatar: ''),
  ];
}

class _FakeSavedOutingsRepo extends Fake implements SavedOutingsRepository {
  final List<SavedOuting> _saved = [];

  @override
  Future<Either<Failure, List<SavedOuting>>> getSaved() async =>
      Right(List.of(_saved));

  @override
  Future<Either<Failure, List<SavedOuting>>> saveOuting(
    SavedOuting outing,
  ) async {
    _saved.removeWhere((item) => item.id == outing.id);
    _saved.add(outing);
    return Right(List.of(_saved));
  }

  @override
  Future<Either<Failure, List<SavedOuting>>> removeSaved(String id) async {
    _saved.removeWhere((item) => item.id == id);
    return Right(List.of(_saved));
  }

  @override
  Future<Either<Failure, List<OutingDraft>>> getDrafts() async =>
      const Right([]);
}

class _FakeDiscoverRepo extends Fake implements DiscoverRepository {
  @override
  Stream<void> get catalogChanges => const Stream.empty();
}

class _FakeSavedLocationsRepo extends Fake implements SavedLocationsRepository {}

class _FakeChatRepo extends Fake implements OutingChatRepository {
  _FakeChatRepo({this.unreadCount = 0});
  final int unreadCount;

  @override
  Future<Either<Failure, OutingChatReadResult>> markRead(
    String outingId,
  ) async => Right(
    OutingChatReadResult(
      outingId: outingId,
      unreadCount: unreadCount,
      unreadChatCount: unreadCount,
    ),
  );

  @override
  List<ChatMessage> cachedMessages(String outingId) => const [];

  @override
  Future<void> clearCache() async {}
}

class _FakeArrivalService extends Fake implements OutingArrivalService {
  @override
  Stream<String> get arrivalChanges => const Stream.empty();

  @override
  Stream<bool> get connectionChanges => const Stream.empty();

  @override
  void retainRealtime(Object owner) {}

  @override
  void releaseRealtime(Object owner) {}

  @override
  Future<OutingArrivalRoster> list(String outingId) async =>
      const OutingArrivalRoster(
        arrivals: [],
        unconfirmed: [],
        open: false,
        closesAt: null,
        radiusMeters: 150,
        opensAt: null,
        maxAccuracyMeters: 50,
        venue: null,
      );
}

class _FailingRoutePreviewRepo extends Fake implements RoutePreviewRepository {
  @override
  Future<Either<Failure, RoutePreviewEntity>> get(
    String account,
    RoutePreviewTarget target,
  ) async => const Left(NetworkFailure('Offline'));
}

class _FakeStartingLocationRepo extends Fake
    implements StartingLocationRepository {
  @override
  Future<Either<Failure, EffectiveStartingLocation>> get(
    String account,
    StartingLocationScope scope,
  ) async => const Right(
    EffectiveStartingLocation(
      status: EffectiveLocationStatus.missing,
      consentPolicyVersion: 'v1',
      inputVersion: 1,
      transportation: TransportationMode.car,
    ),
  );
}

class _FakeNotificationsRepo extends Fake
    implements NotificationsRepository, NotificationPreferencesRepository {
  Map<String, bool> _prefs = {'pushEnabled': true};

  @override
  void clearCache() {}

  @override
  Future<Either<Failure, Map<String, bool>>> updatePreferences(
    Map<String, bool> patch,
  ) async {
    _prefs = {..._prefs, ...patch};
    return Right(_prefs);
  }

  @override
  Future<Either<Failure, NotificationsFeed>> getNotifications({
    bool forceRefresh = false,
  }) async => Right(NotificationsFeed(items: const [], unreadCount: 0, preferences: _prefs));
}

class _FakeTravelRepo extends Fake
    implements LocationTravelNotificationRepository {
  DepartureReminderPreferences current = const DepartureReminderPreferences(
    false,
    10,
  );

  @override
  Future<Either<Failure, DepartureReminderPreferences>> preferences(
    String account,
  ) async => Right(current);

  @override
  Future<Either<Failure, DepartureReminderPreferences>> updatePreferences(
    String account, {
    bool? enabled,
    int? bufferMinutes,
  }) async {
    current = DepartureReminderPreferences(
      enabled ?? current.enabled,
      bufferMinutes ?? current.bufferMinutes,
    );
    return Right(current);
  }
}
