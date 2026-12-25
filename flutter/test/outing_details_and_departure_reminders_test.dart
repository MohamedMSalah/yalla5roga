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
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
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
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_arrival.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/outings_repository.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/saved_outings_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outing_arrival_service.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/effective_starting_location_card.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';

const _l = L10n(Locale('en'));
const _uid = 'viewer-1';

void main() {
  for (final status in [OutingStatus.confirmed, OutingStatus.voting]) {
    testWidgets(
      'EventPage hides starting point and departure reminders for ${status.name} outings',
      (tester) async {
        final outing = Outing(
          id: 'outing-${status.name}',
          image: '',
          title: 'Evening Coffee',
          meta: 'Downtown',
          date: 'Tomorrow',
          time: '8:00 PM',
          groupId: 'group-1',
          createdById: _uid,
          status: status,
          scheduledAt: DateTime.now().add(const Duration(days: 2)),
          location: const PlaceLocation(
            name: 'Downtown Cafe',
            area: 'Cairo',
            latitude: 30.0444,
            longitude: 31.2357,
          ),
        );

        final auth = AuthProvider(repository: _FakeAuthRepo());
        await auth.restoreSession();
        final shell = ShellProvider();
        final groups = GroupsProvider(repository: _FakeGroupsRepo(), shell: shell);
        final outings = OutingsProvider(repository: _FakeOutingsRepo(outing));
        final savedOutings = SavedOutingsProvider(repository: _FakeSavedOutingsRepo());
        final discover = DiscoverProvider(repository: _FakeDiscoverRepo());
        final arrivals = _FakeArrivalService();
        addTearDown(auth.dispose);
        addTearDown(shell.dispose);
        addTearDown(groups.dispose);
        addTearDown(outings.dispose);
        addTearDown(savedOutings.dispose);
        addTearDown(discover.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AppSyncProvider>.value(
                value: _FakeAppSync(),
              ),
              ChangeNotifierProvider.value(value: auth),
              ChangeNotifierProvider.value(value: groups),
              ChangeNotifierProvider.value(value: outings),
              ChangeNotifierProvider.value(value: savedOutings),
              ChangeNotifierProvider.value(value: discover),
              Provider<OutingArrivalService>.value(value: arrivals),
            ],
            child: GetMaterialApp(
              localizationsDelegates: const [
                L10n.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              builder: (context, child) {
                Responsive.init(context);
                return child!;
              },
              home: EventPage(event: outing),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StartingLocationEditor), findsNothing);
        expect(find.byType(EffectiveStartingLocationCard), findsNothing);
        expect(find.text(_l.departureReminders), findsNothing);
        expect(find.text(_l.meetupStartingPoint), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 3));
        outings.clear();
      },
    );
  }

  testWidgets(
    'NotificationSettingsPage hosts departure reminders toggle and preparation selector',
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

      expect(find.text(_l.departureReminders), findsOneWidget);
      expect(find.byType(PreparationTimeSelector), findsNothing);

      await tester.tap(find.bySemanticsLabel(_l.departureReminders));
      await tester.pumpAndSettle();

      expect(travelRepo.current.enabled, isTrue);
      expect(find.byType(PreparationTimeSelector), findsOneWidget);
    },
  );
}

class _FakeAuthRepo extends Fake implements AuthRepository {
  @override
  bool get hasFirebaseSession => true;

  @override
  Future<Either<Failure, User>> getCachedUser() async => const Right(
    User(
      id: _uid,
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
  }) async => const Right([]);
}

class _FakeOutingsRepo extends Fake implements OutingsRepository {
  _FakeOutingsRepo(this._outing);

  final Outing _outing;

  @override
  Future<Either<Failure, OutingSnapshot>> refreshLifecycle({
    String? outingId,
    bool forceRefresh = false,
  }) async => Right(
    OutingSnapshot(
      outings: [_outing],
      suggestions: const [],
      votesByOuting: const {},
      attendanceByOuting: {
        _outing.id: const {_uid: AttendanceStatus.going},
      },
    ),
  );

  @override
  Future<Either<Failure, List<GroupMember>>> guests(String id) async =>
      const Right([]);

  @override
  List<Place> get catalogPlaces => const [];

  @override
  List<GroupMember> membersForOuting(Outing outing) => const [];

  @override
  void clearCache() {}
}

class _FakeSavedOutingsRepo extends Fake implements SavedOutingsRepository {
  @override
  Future<Either<Failure, List<SavedOuting>>> getSaved() async =>
      const Right([]);

  @override
  Future<Either<Failure, List<OutingDraft>>> getDrafts() async =>
      const Right([]);
}

class _FakeDiscoverRepo extends Fake implements DiscoverRepository {
  @override
  Stream<void> get catalogChanges => const Stream.empty();

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getPlaces({
    OutingVibe? vibe,
    bool forceRefresh = false,
  }) async => const Right([]);
}

class _FakeArrivalService extends Fake implements OutingArrivalService {
  @override
  Stream<String> get arrivalChanges => const Stream.empty();

  @override
  Stream<bool> get connectionChanges => const Stream.empty();

  @override
  Future<void> connect() async {}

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
        maxAccuracyMeters: 100,
        venue: null,
      );
}

class _FakeNotificationsRepo extends Fake
    implements NotificationsRepository, NotificationPreferencesRepository {
  Map<String, bool> _prefs = {'pushEnabled': true};

  @override
  Future<Either<Failure, NotificationsFeed>> getNotifications({
    bool forceRefresh = false,
  }) async => Right(
    NotificationsFeed(unreadCount: 0, items: const [], preferences: _prefs),
  );

  @override
  Future<Either<Failure, Map<String, bool>>> updatePreferences(
    Map<String, bool> patch,
  ) async {
    _prefs = {..._prefs, ...patch};
    return Right(_prefs);
  }
  @override
  void clearCache() {}
}

class _FakeAppSync extends Fake implements AppSyncProvider {
  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}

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
