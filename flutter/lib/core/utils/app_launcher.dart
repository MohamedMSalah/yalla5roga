import 'package:latlong2/latlong.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

enum NavigationApp { deviceMaps, googleMaps, appleMaps, waze, browser }

class AppLauncher {
  const AppLauncher._();

  static Uri _directionsUri(
    NavigationApp app,
    double latitude,
    double longitude,
  ) {
    final destination = '$latitude,$longitude';
    return switch (app) {
      NavigationApp.deviceMaps => Uri.parse('geo:$destination?q=$destination'),
      NavigationApp.googleMaps =>
        defaultTargetPlatform == TargetPlatform.iOS
            ? Uri.parse(
                'comgooglemaps://?daddr=$destination&directionsmode=driving',
              )
            : Uri.parse('google.navigation:q=$destination'),
      NavigationApp.appleMaps => Uri.parse('maps://?daddr=$destination'),
      NavigationApp.waze => Uri.parse('waze://?ll=$destination&navigate=yes'),
      NavigationApp.browser => Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': destination,
      }),
    };
  }

  static Future<List<NavigationApp>> availableNavigationApps({
    required double latitude,
    required double longitude,
  }) async {
    final native = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => const [
        NavigationApp.appleMaps,
        NavigationApp.googleMaps,
        NavigationApp.waze,
      ],
      TargetPlatform.android => const [
        NavigationApp.deviceMaps,
        NavigationApp.googleMaps,
        NavigationApp.waze,
      ],
      _ => const <NavigationApp>[],
    };
    final available = <NavigationApp>[];
    for (final app in native) {
      try {
        if (await canLaunchUrl(_directionsUri(app, latitude, longitude))) {
          available.add(app);
        }
      } catch (_) {
        // A platform without URL handlers can still open the browser route.
      }
    }
    return [...available, NavigationApp.browser];
  }

  static Future<bool> openDirectionsIn({
    required NavigationApp app,
    required double latitude,
    required double longitude,
  }) async {
    try {
      return await launchUrl(
        _directionsUri(app, latitude, longitude),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  static Future<bool> open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openMaps({
    double? latitude,
    double? longitude,
    String? query,
  }) async {
    try {
      if (latitude != null && longitude != null) {
        final label = (query == null || query.isEmpty)
            ? '$latitude,$longitude'
            : query;
        final geo = Uri.parse(
          'geo:$latitude,$longitude?q=${Uri.encodeComponent('$latitude,$longitude($label)')}',
        );
        if (await canLaunchUrl(geo)) {
          return await launchUrl(geo, mode: LaunchMode.externalApplication);
        }
        return await launchUrl(
          Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': '$latitude,$longitude',
          }),
          mode: LaunchMode.externalApplication,
        );
      }
      if (query != null && query.trim().isNotEmpty) {
        return await launchUrl(
          Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': query.trim(),
          }),
          mode: LaunchMode.externalApplication,
        );
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static bool _isValidCoordinate(LatLng? point) =>
      point != null &&
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      point.latitude.abs() <= 90 &&
      point.longitude.abs() <= 180;

  static Future<bool> openDirections({
    LatLng? origin,
    double? latitude,
    double? longitude,
    required String query,
  }) async {
    final destination = latitude != null && longitude != null
        ? '$latitude,$longitude'
        : query.trim();
    if ((latitude != null &&
            longitude != null &&
            !_isValidCoordinate(LatLng(latitude, longitude))) ||
        destination.isEmpty ||
        (origin != null && !_isValidCoordinate(origin)))
      return false;
    try {
      return await launchUrl(
        Uri.https('www.google.com', '/maps/dir/', {
          'api': '1',
          if (origin != null)
            'origin': '${origin.latitude},${origin.longitude}',
          'destination': destination,
        }),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  static Future<bool> shareOnWhatsApp(String message) async {
    try {
      final native = Uri.parse(
        'whatsapp://send?text=${Uri.encodeComponent(message)}',
      );
      if (await canLaunchUrl(native)) {
        return await launchUrl(native, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(
        Uri.https('wa.me', '/', {'text': message}),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  /// Opens a server-built `https://wa.me/<digits>?text=...` click-to-chat URL.
  static Future<bool> openWhatsAppUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await open(url);
    } catch (_) {
      return false;
    }
  }
}
