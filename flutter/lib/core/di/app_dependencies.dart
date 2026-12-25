import 'package:yalla_5roga/core/security/app_attestation.dart';

import 'dart:async';

import 'package:yalla_5roga/core/cache/private_app_database.dart';
import 'package:yalla_5roga/core/cache/private_preferences.dart';

import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_rating_updates.dart';
import 'package:yalla_5roga/features/place_reviews/domain/repositories/place_reviews_repository.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/core/cache/personal_location_cache.dart';
import 'package:yalla_5roga/features/saved_locations/data/datasources/saved_location_snapshot_store.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/features/chat/data/datasources/chat_send_queue.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/cache/cached_remote.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/core/di/repository_factory.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_transportation_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/location_travel_notification_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/data/datasources/socket_smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_resources.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/media/media_url_resolver.dart';
import 'package:yalla_5roga/core/media/media_url_store.dart';
import 'package:yalla_5roga/core/monitoring/startup_trace.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics_interceptor.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/network/diagnostics/mobile_telemetry.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/features/auth/data/datasources/firebase_auth_service.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/invites/presentation/providers/invite_deep_link_provider.dart';
import 'package:yalla_5roga/features/invitations/presentation/providers/invitations_provider.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/fcm_token_remote_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_local_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/repositories/push_messaging_repository_impl.dart';
import 'package:yalla_5roga/features/notifications/data/services/fcm_messaging_service.dart';
import 'package:yalla_5roga/features/notifications/data/services/local_notifications_service.dart';
import 'package:yalla_5roga/features/notifications/data/services/interactive_notification_handler.dart';
import 'package:yalla_5roga/features/notifications/data/services/notification_action_dispatcher.dart';
import 'package:yalla_5roga/features/notifications/data/services/notification_sync_service.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/outings/data/datasources/outing_arrivals_remote_datasource.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outing_arrival_service.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/location_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/providers/settings_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

class AppDependencies {
  const AppDependencies({
    required this.config,
    required this.theme,
    required this.locale,
    required this.auth,
    required this.notifications,
    required this.fcm,
    required this.inviteDeepLinks,
    required this.outingChat,
    required this.outings,
    required this.outingArrivals,
    required this.savedOutings,
    required this.savedLocations,
    required this.locationPrivacy,
    required this.transportationPreferences,
    required this.shell,
    required this.groups,
    required this.discover,
    required this.catalogInstallation,
    required this.placeReviews,
    required this.placeRatingUpdates,
    required this.settings,
    required this.geocoding,
    required this.smartMeetup,
    required this.meetupDiscovery,
    required this.meetupTransportation,
    required this.locationTravelNotifications,
    required this.smartMeetupRealtime,
    required this.startingLocation,
    required this.routePreview,
    required this.prefs,
    required this.sync,
    required this.invitations,
    required this.mediaUrls,
    required this.mediaUploads,
  });

  final AppConfig config;
  final ThemeProvider theme;
  final LocaleProvider locale;
  final AuthProvider auth;
  final NotificationsProvider notifications;
  final FcmProvider fcm;
  final InviteDeepLinkProvider inviteDeepLinks;
  final OutingChatProvider outingChat;
  final OutingsProvider outings;
  final OutingArrivalService outingArrivals;
  final SavedOutingsProvider savedOutings;
  final SavedLocationsProvider savedLocations;
  final LocationPrivacyProvider locationPrivacy;
  final TransportationPreferencesProvider transportationPreferences;
  final ShellProvider shell;
  final GroupsProvider groups;
  final DiscoverProvider discover;
  final CatalogInstallationControl catalogInstallation;
  final PlaceReviewsRepository placeReviews;
  final PlaceRatingUpdates placeRatingUpdates;
  final SettingsProvider settings;
  final LocationRepository geocoding;
  final SmartMeetupRepository smartMeetup;
  final MeetupDiscoveryRepository meetupDiscovery;
  final MeetupTransportationRepository meetupTransportation;
  final LocationTravelNotificationRepository locationTravelNotifications;
  final SmartMeetupRealtime smartMeetupRealtime;
  final StartingLocationRepository startingLocation;
  final RoutePreviewRepository routePreview;
  final SharedPreferences prefs;
  final AppSyncProvider sync;
  final InvitationsProvider invitations;
  final MediaUrlResolver mediaUrls;
  final MediaUploadService mediaUploads;

  static Future<AppDependencies> create({
    AppConfig? config,
    void Function(String)? onStage,
  }) async {
    final appConfig = config ?? AppConfig.instance;
    onStage?.call('storage');
    final prefs = await PrivatePreferences.load(
      await SharedPreferences.getInstance(),
      await PrivateAppDatabase().open(),
    );
    onStage?.call('dependencies');
    final networkInfo = NetworkInfoImpl(Connectivity());
    YallaMapResources.instance.initialize(networkInfo);

    final firebaseAuth = FirebaseAuthService();
    String? uid() => firebaseAuth.currentUser?.uid;
    final snapshots = OfflineSnapshots(prefs, uid, appConfig.apiBaseUrl);
    final queue = ChatSendQueue(prefs, uid, appConfig.apiBaseUrl);
    final authInterceptor = AuthInterceptor(
      currentUserId: uid,
      tokenProvider: ({bool forceRefresh = false}) =>
          firebaseAuth.idToken(forceRefresh: forceRefresh),
    );

    final dio = Dio(
      BaseOptions(
        baseUrl: appConfig.apiBaseUrl,
        connectTimeout: appConfig.connectTimeout,
        receiveTimeout: appConfig.receiveTimeout,
        sendTimeout: appConfig.connectTimeout,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    authInterceptor.bind(dio);
    dio.interceptors.addAll([
      AppAttestation(appConfig.apiBaseUrl),
      RequestDiagnosticsInterceptor(
        currentUserId: uid,
        telemetry: MobileTelemetry(dio, uid),
      ),
      authInterceptor,
      ErrorInterceptor(),
    ]);
    if (kDebugMode) {
      RequestDiagnostics.instance.clear();
      cachedRemoteDeduper.clear();
    }

    AppSyncProvider? activeSync;
    final apiClient = ApiClient(
      dio,
      snapshots: snapshots,
      networkInfo: networkInfo,
      onReadFailure: () => activeSync?.retrySynchronization(),
    );
    final repos = RepositoryFactory(
      apiClient: apiClient,
      networkInfo: networkInfo,
      prefs: prefs,
      firebaseAuth: firebaseAuth,
      config: appConfig,
    );

    final mediaStore = MediaUrlStore(prefs);
    final mediaUrls = MediaUrlResolver(
      apiClient: apiClient,
      store: mediaStore,
      uidProvider: uid,
    );
    MediaUrlResolver.active = mediaUrls;
    final mediaUploads = MediaUploadService(
      apiClient: apiClient,
      apiBaseUrl: appConfig.apiBaseUrl,
    );

    final authRepository = repos.auth();
    final outingsRepository = repos.outings();
    final groupsRepository = repos.groups();
    final discoverRepository = repos.discover();
    final savedOutingsRepository = repos.savedOutings(
      mediaUploads: mediaUploads,
    );

    late final Future<void> Function(String) purgeDeletedAccount;
    final auth = AuthProvider(
      repository: authRepository,
      purgeDeletedAccount: (uid) => purgeDeletedAccount(uid),
    );
    onStage?.call('session');
    await auth.restoreSession();
    onStage?.call('providers');
    final locale = LocaleProvider(prefs);

    MemberDisplayName.memberByPhoneLookup = groupsRepository.memberByPhone;

    OutingChatProvider? activeChat;
    SocketSmartMeetupRealtime? activeMeetupRealtime;
    final localNotifications = LocalNotificationsService(
      language: () => locale.locale.languageCode,
      client: apiClient,
      currentUserId: uid,
      isViewingChat: (id) =>
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          activeChat?.isViewing(id) == true,
      isViewingMeetup: (id) =>
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          activeMeetupRealtime?.isViewingSession(id) == true,
    );
    final notificationActions = NotificationActionDispatcher(
      handler: InteractiveNotificationHandler(apiClient),
      currentUserId: uid,
      onSuccess: (payload) async {
        await localNotifications.completeAction(payload);
        activeSync?.notificationsChanged(
          groupId: payload.groupId,
          outingId: payload.outingId,
        );
      },
      onFailure: localNotifications.showActionFailure,
    );
    localNotifications.onAction = (payload) async {
      await notificationActions.dispatch(payload);
    };
    final notificationsLocal = NotificationsLocalDataSource(
      origin: appConfig.apiBaseUrl,
    );
    final fcmMessaging = FcmMessagingService(
      prefs: prefs,
      localNotifications: localNotifications,
      inbox: notificationsLocal,
      currentUserId: uid,
    );
    fcmMessaging.onCatalogUpdate = discoverRepository.catalogUpdateReceived;
    final pushMessaging = PushMessagingRepositoryImpl(
      messaging: fcmMessaging,
      tokenRemote: FcmTokenRemoteDataSource(
        apiClient,
        language: () => locale.locale.languageCode,
      ),
      currentUserId: uid,
    );
    firebaseAuth.beforeSignOut = () async {
      final previous = uid();
      try {
        await pushMessaging.pauseRegistrationForLogout().timeout(
          const Duration(seconds: 5),
        );
      } catch (_) {
        // Continue unregistering and deleting the current token.
      }
      final tokens = {fcmMessaging.token, fcmMessaging.previousToken}.nonNulls;
      if (previous != null && tokens.isNotEmpty) {
        try {
          final remote = FcmTokenRemoteDataSource(apiClient);
          await Future.wait([
            for (final token in tokens)
              remote.unregister(token, expectedUserId: previous),
          ]).timeout(const Duration(seconds: 5));
        } catch (_) {
          /* Offline logout still clears local identity. */
        }
      }
      try {
        await FirebaseMessaging.instance.deleteToken().timeout(
          const Duration(seconds: 5),
        );
      } catch (_) {
        /* Recipient checks also reject stale pushes. */
      }
      await fcmMessaging.forgetToken();
      if (previous != null) {
        await notificationActions.clearAccount(previous);
        await localNotifications.clearAccount(previous);
      }
    };
    // FCM (local notifications + getToken) is deferred until after first frame.
    locale.addListener(() => unawaited(pushMessaging.refreshRegistration()));
    final fcm = FcmProvider(
      messaging: pushMessaging,
      onDispose: () => unawaited(pushMessaging.dispose()),
      actionDispatcher: (payload) => notificationActions.dispatch(payload),
    );

    // Feature data loads when MainShell mounts — not during splash/auth boot.
    final outings = OutingsProvider(
      repository: outingsRepository,
      mediaUploads: mediaUploads,
    );
    var historyKey = '';
    Timer? historyRefresh;
    outings.addListener(() {
      final next = outings.history.take(1000).map((o) => o.id).join(',');
      if (next == historyKey) return;
      historyKey = next;
      historyRefresh?.cancel();
      historyRefresh = Timer(
        const Duration(seconds: 2),
        () => unawaited(discoverRepository.checkCatalogVersion(force: true)),
      );
    });
    final shell = ShellProvider();
    final groups = GroupsProvider(
      activitySnapshots: snapshots,
      repository: groupsRepository,
      shell: shell,
      mediaUploads: mediaUploads,
    );
    String? activeLocationsAccount() =>
        auth.isAuthenticated ? auth.user?.id : null;
    final personalLocationCache = PersonalLocationCache(
      activeLocationsAccount,
      appConfig.apiBaseUrl,
    );
    final savedLocationsRepository = repos.savedLocations(
      activeLocationsAccount,
    );
    final transportationPreferences = TransportationPreferencesProvider(
      savedLocationsRepository,
      activeLocationsAccount(),
      cache: personalLocationCache,
    );
    final savedLocations = SavedLocationsProvider(
      SavedLocationUseCases(savedLocationsRepository),
      activeLocationsAccount(),
      localStore: SavedLocationSnapshotStore(snapshots, personalLocationCache),
    );
    final locationPrivacy = LocationPrivacyProvider(
      repos.locationPrivacy(
        activeLocationsAccount,
        cache: personalLocationCache,
      ),
      groupsRepository,
      activeLocationsAccount(),
    );
    unawaited(locationPrivacy.restoreCachedPrivacy());
    final placeRatingUpdates = PlaceRatingUpdates(
      discoverRepository.invalidatePlaceRatings,
    );
    final discover = DiscoverProvider(
      repository: discoverRepository,
      onSavedPlaceRemoved: savedLocations.savedPlaceRemoved,
    );
    final savedOutings = SavedOutingsProvider(
      repository: savedOutingsRepository,
    );
    final inviteDeepLinks = InviteDeepLinkProvider(
      prefs: prefs,
      isAuthenticated: () => auth.isAuthenticated,
      groups: groups,
      shell: shell,
    );

    final outingChatSocket = OutingChatSocketClient(
      baseUrl: appConfig.apiBaseUrl,
      tokenProvider: ({bool forceRefresh = false}) =>
          firebaseAuth.idToken(forceRefresh: forceRefresh),
    );

    final chatRepository = repos.outingChat(queue);
    final notificationsRepository = repos.notifications(
      notificationsLocal,
      activeUserId: () => auth.user?.id,
    );
    final notificationSync = NotificationSyncService(
      repository: notificationsRepository,
      socket: outingChatSocket,
    );
    final notifications = NotificationsProvider(
      repository: notificationsRepository,
      inbox: notificationsRepository,
      onSynchronized: (userId, items, unread, preferences) async {
        if (uid() == userId) {
          await localNotifications.reconcile(items, unread, preferences);
        }
      },
      onDeleted: localNotifications.removeInboxNotification,
    );
    final invitations = InvitationsProvider(repository: repos.invitations());
    late final AppSyncProvider sync;
    final outingChat = OutingChatProvider(
      repository: chatRepository,
      sendUpdates: queue.updates,
      onQueued: () => sync.sendsChanged(),
      persistLiveMessage: chatRepository.persistLiveMessage,
      socketClient: outingChatSocket,
    );
    activeChat = outingChat;
    String? notificationAccount;
    auth.addListener(() {
      final next = auth.isAuthenticated ? auth.user?.id : null;
      savedLocations.bindAccount(next);
      locationPrivacy.bindAccount(next);
      transportationPreferences.bindAccount(next);
      if (next == notificationAccount) return;
      placeRatingUpdates.clear();
      discover.clear();
      final previous = notificationAccount;
      notificationAccount = next;
      unawaited(discoverRepository.actualPosition(null, null));
      pushMessaging.resetRegistration();
      fcm.bindAccount(next);
      if (previous != null) {
        unawaited(personalLocationCache.clear(previous));
        unawaited(notificationActions.clearAccount(previous));
        unawaited(localNotifications.clearAccount(previous));
      }
      if (next != null) {
        unawaited(locationPrivacy.restoreCachedPrivacy());
        unawaited(fcm.refreshToken());
      }
    });
    sync = AppSyncProvider(
      groupActivity: groups,
      onCatalogRecovery: discoverRepository.checkCatalogVersion,
      onCatalogForeground: (foreground) {
        discoverRepository.catalogForegroundChanged(foreground);
        if (foreground) {
          unawaited(fcmMessaging.recoverCatalogSignal());
          unawaited(fcm.refreshToken());
        }
      },
      chat: outingChat,
      savedOutings: savedOutings,
      auth: auth,
      network: networkInfo,
      socket: outingChatSocket,
      snapshots: snapshots,
      queue: queue,
      flushSends: chatRepository.flushSends,
      groups: groups,
      outings: outings,
      notifications: notifications,
      notificationSync: notificationSync,
      invitations: invitations,
      clearMediaCache: mediaUrls.clearForAccount,
      onNotificationRecovery: notificationActions.retryPending,
      onSavedLocationRecovery: () => savedLocations.recover(revalidate: true),
      hasPendingLocationPrivacy: () => locationPrivacy.hasPendingPrivacy,
      onLocationSettingsChanged: () async {
        await Future.wait([
          savedLocations.invalidateLoaded(),
          locationPrivacy.refreshLoaded(),
          transportationPreferences.refreshLoaded(),
        ]);
      },
      onLocationGroupMembershipChanged: locationPrivacy.invalidateGroup,
    );
    purgeDeletedAccount = (userId) async {
      await Future.wait([
        snapshots.clear(userId),
        queue.clear(userId),
        chatRepository.local.clearAccount(userId),
        savedOutingsRepository.clearAccount(userId),
        personalLocationCache.clear(userId),
        notificationsLocal.clearAccount(userId),
        notificationActions.clearAccount(userId),
        localNotifications.clearAccount(userId),
        inviteDeepLinks.clearPendingInvitation(),
        mediaUrls.clearForAccount(userId),
        outingChatSocket.disconnect(),
      ]);
    };
    activeSync = sync;
    final meetup = repos.smartMeetup();
    activeMeetupRealtime = SocketSmartMeetupRealtime(
      outingChatSocket,
      () => auth.isAuthenticated ? auth.user?.id : null,
    );
    final dependencies = AppDependencies(
      sync: sync,
      catalogInstallation: discoverRepository,
      config: appConfig,
      theme: ThemeProvider(prefs),
      locale: locale,
      auth: auth,
      notifications: notifications,
      fcm: fcm,
      inviteDeepLinks: inviteDeepLinks,
      outingChat: outingChat,
      outings: outings,
      outingArrivals: OutingArrivalService(
        OutingArrivalsRemoteDataSource(apiClient),
        outingChatSocket,
      ),
      savedOutings: savedOutings,
      savedLocations: savedLocations,
      locationPrivacy: locationPrivacy,
      transportationPreferences: transportationPreferences,
      shell: shell,
      groups: groups,
      discover: discover,
      placeReviews: repos.placeReviews(() => auth.user?.id),
      placeRatingUpdates: placeRatingUpdates,
      settings: SettingsProvider(),
      geocoding: repos.geocoding(discoverRepository),
      smartMeetup: meetup,
      meetupDiscovery: meetup,
      meetupTransportation: meetup,
      locationTravelNotifications: repos.locationTravelNotifications(),
      smartMeetupRealtime: activeMeetupRealtime,
      startingLocation: repos.startingLocation(),
      routePreview: repos.routePreview(),
      prefs: prefs,
      invitations: invitations,
      mediaUrls: mediaUrls,
      mediaUploads: mediaUploads,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      StartupTrace.mark('catalog_scheduled');
      try {
        await discoverRepository.checkCatalogVersion();
      } catch (_) {
        // AppSyncProvider retries catalog recovery on connectivity changes.
        StartupTrace.mark('catalog_deferred');
      }
    });
    return dependencies;
  }
}
