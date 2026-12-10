import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_rating_updates.dart';
import 'package:yalla_5roga/features/place_reviews/domain/repositories/place_reviews_repository.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/di/app_dependencies.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/media/media_url_resolver.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/navigation/app_page_transition.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/utils/app_permissions.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_transportation_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/location_travel_notification_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/catalog_notifications_bootstrap.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/invitations/presentation/providers/invitations_provider.dart';
import 'package:yalla_5roga/features/invites/presentation/providers/invite_deep_link_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/location_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outing_arrival_service.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/providers/settings_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/location_onboarding_gate.dart';
import 'package:yalla_5roga/features/splash/presentation/pages/splash_page.dart';
import 'package:yalla_5roga/features/splash/presentation/providers/onboarding_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/pages/auth_page.dart';

class App extends StatelessWidget {
  const App({super.key, required this.deps});

  final AppDependencies deps;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppSyncProvider>.value(value: deps.sync),
        Provider<AppDependencies>.value(value: deps),
        Provider<AppConfig>.value(value: deps.config),
        ChangeNotifierProvider<MediaUrlResolver>.value(value: deps.mediaUrls),
        Provider<MediaUploadService>.value(value: deps.mediaUploads),
        ChangeNotifierProvider<ThemeProvider>.value(value: deps.theme),
        ChangeNotifierProvider<LocaleProvider>.value(value: deps.locale),
        ChangeNotifierProvider<AuthProvider>.value(value: deps.auth),
        ChangeNotifierProvider<NotificationsProvider>.value(
          value: deps.notifications,
        ),
        ChangeNotifierProvider<FcmProvider>.value(value: deps.fcm),
        ChangeNotifierProvider<InviteDeepLinkProvider>.value(
          value: deps.inviteDeepLinks,
        ),
        ChangeNotifierProvider<OutingChatProvider>.value(
          value: deps.outingChat,
        ),
        ChangeNotifierProvider<OutingsProvider>.value(value: deps.outings),
        Provider<OutingArrivalService>.value(value: deps.outingArrivals),
        ChangeNotifierProvider<SavedOutingsProvider>.value(
          value: deps.savedOutings,
        ),
        ChangeNotifierProvider<ShellProvider>.value(value: deps.shell),
        ChangeNotifierProvider<GroupsProvider>.value(value: deps.groups),
        ChangeNotifierProvider<InvitationsProvider>.value(
          value: deps.invitations,
        ),
        ChangeNotifierProvider<DiscoverProvider>.value(value: deps.discover),
        Provider<CatalogInstallationControl>.value(
          value: deps.catalogInstallation,
        ),
        Provider<PlaceReviewsRepository>.value(value: deps.placeReviews),
        ChangeNotifierProvider<PlaceRatingUpdates>.value(
          value: deps.placeRatingUpdates,
        ),
        ChangeNotifierProvider<TransportationPreferencesProvider>.value(
          value: deps.transportationPreferences,
        ),
        ChangeNotifierProvider<SavedLocationsProvider>.value(
          value: deps.savedLocations,
        ),
        ChangeNotifierProvider<LocationPrivacyProvider>.value(
          value: deps.locationPrivacy,
        ),
        ChangeNotifierProvider<SettingsProvider>.value(value: deps.settings),
        Provider<LocationRepository>.value(value: deps.geocoding),
        Provider<SmartMeetupRepository>.value(value: deps.smartMeetup),
        Provider<MeetupDiscoveryRepository>.value(value: deps.meetupDiscovery),
        Provider<MeetupTransportationRepository>.value(
          value: deps.meetupTransportation,
        ),
        Provider<LocationTravelNotificationRepository>.value(
          value: deps.locationTravelNotifications,
        ),
        Provider<SmartMeetupRealtime>.value(value: deps.smartMeetupRealtime),
        Provider<RoutePreviewRepository>.value(value: deps.routePreview),
        Provider<StartingLocationRepository>.value(
          value: deps.startingLocation,
        ),
        Provider<SharedPreferences>.value(value: deps.prefs),
      ],
      child: Consumer2<ThemeProvider, LocaleProvider>(
        builder: (context, theme, locale, _) {
          final resolvedLocale = locale.locale;
          // GetMaterialApp reads Get.locale before its locale parameter.
          Get.locale = resolvedLocale;
          return GetMaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            // iOS keeps the native cupertino push (edge-swipe back); other
            // platforms use the RTL-aware fade-slide in AppPageTransition.
            defaultTransition: AppPageTransition.defaultTransition(),
            customTransition: AppPageTransition(),
            transitionDuration: AppMotion.emphasis,
            theme: AppTheme.light(resolvedLocale),
            darkTheme: AppTheme.dark(resolvedLocale),
            themeMode: theme.themeMode,
            locale: resolvedLocale,
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: deps.auth.isAuthenticated
                ? const LocationOnboardingGate()
                : deps.prefs.getBool(OnboardingProvider.completionKey) == true
                ? const AuthPage()
                : const SplashPage(),
            builder: (context, child) {
              Responsive.init(context);
              final theme = Theme.of(context);
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(
                    MediaQuery.textScalerOf(context).scale(1).clamp(0.9, 1.15),
                  ),
                ),
                child: Theme(
                  data: theme.copyWith(
                    textTheme: theme.textTheme.apply(
                      // Use fontScale (shortest-side aware) so fold-open /
                      // landscape do not oversize Material text.
                      fontSizeFactor: Responsive.fontScale,
                    ),
                  ),
                  child: CatalogNotificationsBootstrap(
                    child: _PushBootstrap(
                      child: _MediaProgress(
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _MediaProgress extends StatelessWidget {
  const _MediaProgress({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MediaUploadProgress?>(
      valueListenable: context.read<MediaUploadService>().progress,
      child: child,
      builder: (context, progress, child) {
        final l10n = context.l10n;
        final label = switch (progress?.stage) {
          MediaUploadStage.compressing => l10n.imageCompressing,
          MediaUploadStage.uploading => l10n.imageUploading,
          MediaUploadStage.verifying => l10n.imageVerifying,
          null => null,
        };
        return Stack(
          fit: StackFit.expand,
          children: [
            child!,
            if (progress != null)
              PositionedDirectional(
                top: MediaQuery.paddingOf(context).top,
                start: 0,
                end: 0,
                child: IgnorePointer(
                  child: LinearProgressIndicator(
                    semanticsLabel: label,
                    value: progress.fraction,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Wires push + invite deep-link listeners after the first frame.
///
/// Notification permission is requested later, once the home feed is visible.
class _PushBootstrap extends StatefulWidget {
  const _PushBootstrap({required this.child});

  final Widget child;

  @override
  State<_PushBootstrap> createState() => _PushBootstrapState();
}

class _PushBootstrapState extends State<_PushBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final inviteLinks = context.read<InviteDeepLinkProvider>();
      unawaited(inviteLinks.initialize());
      final fcm = context.read<FcmProvider>();
      // Listeners and local notifications run after the first frame.
      // getToken waits until notification permission is settled.
      await fcm.initialize();
      if (!mounted) return;
      if (!await AppPermissions.isNotificationGranted || !mounted) return;
      await fcm.refreshToken();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
