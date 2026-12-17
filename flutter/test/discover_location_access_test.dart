import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_location_message.dart';

class _Repository extends Fake implements DiscoverRepository {
  @override
  Stream<void> get catalogChanges => const Stream.empty();
}

class _Location extends MapLocation {
  final pending = Completer<MapLocationFix>();
  final requests = <bool>[];
  @override
  Future<bool> get permitted async => false;
  @override
  Future<MapLocationFix?> previous() async => null;
  @override
  Future<MapLocationFix> locateFix({required bool requestPermission}) {
    requests.add(requestPermission);
    return pending.future;
  }
}

void main() {
  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  testWidgets(
    'passive checks never prompt and an explicit retry can ask again',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      var prompts = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isLocationServiceEnabled') return true;
        if (call.method == 'requestPermission') prompts++;
        return 0; // LocationPermission.denied
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const location = MapLocation();
      await location.locateFix(requestPermission: false);
      expect(prompts, 0);
      final first = await location.locateFix(requestPermission: true);
      expect(first.issue, MapLocationIssue.denied);
      await location.locateFix(requestPermission: false);
      expect(prompts, 1);
      await location.locateFix(requestPermission: true);
      expect(prompts, 2);
    },
  );
  for (final locale in L10n.supportedLocales) {
    testWidgets('Discover permission actions in $locale', (tester) async {
      final l = L10n(locale);
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      for (final issue in MapLocationIssue.values) {
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: SizedBox(
                width: 235,
                height: 140,
                child: DiscoverLocationMessage(
                  issue: issue,
                  onLocate: () => calls.add('locate'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (issue == MapLocationIssue.disabled) {
          expect(find.text(l.locationDisabled), findsOneWidget);
        }
        final label = switch (issue) {
          MapLocationIssue.denied => l.allowLocation,
          MapLocationIssue.unavailable => l.retry,
          _ => l.openAppSettings,
        };
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(calls, [
          switch (issue) {
            MapLocationIssue.disabled => 'openLocationSettings',
            MapLocationIssue.deniedForever => 'openAppSettings',
            _ => 'locate',
          },
        ]);
        calls.clear();
      }
    });
  }

  test('revoked permission clears the marker without a new prompt', () async {
    final location = _Location();
    final provider = DiscoverMapProvider(_Repository(), location: location)
      ..userLocation = const LatLng(1, 2);
    addTearDown(provider.dispose);
    location.pending.complete((
      point: null,
      accuracy: null,
      timestamp: null,
      issue: MapLocationIssue.denied,
    ));
    await provider.refreshLocationAccess();
    expect(location.requests, [false]);
    expect(provider.userLocation, isNull);
    expect(provider.locationIssue, MapLocationIssue.denied);
  });

  test(
    'service switch invalidates an in-flight fix and recovery is passive',
    () async {
      final location = _Location();
      final provider = DiscoverMapProvider(_Repository(), location: location);
      addTearDown(provider.dispose);
      final task = provider.locate(recenter: false);
      provider.locationDisabled();
      location.pending.complete((
        point: const LatLng(1, 2),
        accuracy: 10.0,
        timestamp: null,
        issue: null,
      ));
      await task;
      expect(provider.userLocation, isNull);
      expect(provider.locationIssue, MapLocationIssue.disabled);
      await provider.refreshLocationAccess();
      expect(provider.userLocation, const LatLng(1, 2));
      expect(provider.locationIssue, isNull);
      expect(location.requests, [true, false]);
    },
  );
}
