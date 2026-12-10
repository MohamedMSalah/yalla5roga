import 'package:dartz/dartz.dart' show Either, Left, Right;
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_location_local_store.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/add_edit_location_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';

import 'support/location_screen_capture.dart';

const _l = L10n(Locale('en'));

void main() {
  testWidgets(
    'first setup saves the manually selected point only after server confirmation',
    (tester) async {
      final createPlatform = ml.MapLibrePlatform.createInstance;
      ml.MapLibrePlatform.createInstance = _MapSurface.new;
      addTearDown(() => ml.MapLibrePlatform.createInstance = createPlatform);
      await tester.binding.setSurfaceSize(const Size(412, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = _Locations();
      final captureKey = GlobalKey();
      await loadLocationCaptureFonts(tester);
      final local = _LocationStore();
      final provider = SavedLocationsProvider(
        api,
        'fixture-account',
        localStore: local,
      );
      addTearDown(provider.dispose);
      var completed = false;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            Provider<LocationRepository>.value(value: _Lookup()),
          ],
          child: RepaintBoundary(
            key: captureKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.dark,
                fontFamily: locationCaptureFontFamily,
              ),
              localizationsDelegates: const [
                L10n.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              builder: (context, child) {
                Responsive.init(context);
                return child!;
              },
              home: StatefulBuilder(
                builder: (context, setState) => completed
                    ? const Scaffold(body: Text('Setup complete'))
                    : AddEditLocationPage(
                        onSetupComplete: () => setState(() => completed = true),
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l.savedLocationSetUpFirst), findsOneWidget);
      for (final type in [
        _l.savedLocationHome,
        _l.savedLocationWork,
        _l.savedLocationGym,
        _l.savedLocationUniversity,
        _l.savedLocationParents,
        _l.savedLocationCustom,
      ]) {
        expect(find.text(type), findsOneWidget);
      }
      final name = find.widgetWithText(TextField, _l.savedLocationName);
      await tester.tap(find.text(_l.savedLocationWork));
      await tester.pump();
      expect(
        tester.widget<TextField>(name).controller!.text,
        _l.savedLocationWork,
      );
      await tester.enterText(name, 'The Workshop');
      await tester.tap(find.text(_l.savedLocationHome));
      await tester.pump();
      expect(tester.widget<TextField>(name).controller!.text, 'The Workshop');
      final save = find.widgetWithText(
        GradientActionButton,
        _l.savedLocationSave,
      );
      expect(tester.widget<GradientActionButton>(save).onTap, isNull);

      const point = LatLng(30.04, 31.21);
      tester.widget<YallaMapView>(find.byType(YallaMapView)).onTap!(point);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await captureLocationScreen(
        tester,
        captureKey,
        'saved-location-editor-host-no-map.png',
      );
      final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switchTile.value, isTrue);
      expect(switchTile.onChanged, isNull);

      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(completed, isFalse);
      expect(local.queueWrites, 0);
      expect(provider.pending, isEmpty);
      expect(provider.writeFailure, isA<NetworkFailure>());

      api.offline = false;
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(completed, isTrue);
      expect(find.text('Setup complete'), findsOneWidget);
      expect(api.received?.name, 'The Workshop');
      expect(api.received?.latitude, point.latitude);
      expect(api.received?.longitude, point.longitude);
      expect(api.received?.address, isNull);
      expect(api.received?.setAsDefault, isTrue);
      await tester.pump(const Duration(seconds: 2));
    },
  );
}

class _MapSurface extends ml.MapLibrePlatform {
  @override
  Widget buildView(
    Map<String, dynamic> params,
    ml.OnPlatformViewCreatedCallback onCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestures,
  ) => const SizedBox.expand();
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Lookup extends Fake implements LocationRepository {
  @override
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  }) async => const LocationLookup(available: false);
}

class _Locations extends Fake implements SavedLocationUseCases {
  bool offline = true;
  SavedLocationDraft? received;

  @override
  Future<Either<Failure, SavedLocationSnapshot>> load() async =>
      const Right((locations: [], defaultLocation: null));

  @override
  Future<Either<Failure, SavedLocation>> save(
    SavedLocationDraft draft, {
    String? id,
  }) async {
    if (offline) return const Left(NetworkFailure());
    received = draft;
    return Right(
      SavedLocation(
        id: draft.clientId!,
        name: draft.name,
        type: draft.type,
        latitude: draft.latitude,
        longitude: draft.longitude,
        isDefault: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
  }
}

class _LocationStore implements SavedLocationLocalStore {
  int queueWrites = 0;
  @override
  Future<SavedLocationSnapshot?> read(String owner) async => null;
  @override
  Future<bool> write(String owner, SavedLocationSnapshot? view) async => true;
  @override
  Future<List<PendingLocationChange>> pending(String owner) async => const [];
  @override
  Future<bool> writePending(
    String owner,
    List<PendingLocationChange> changes,
  ) async {
    queueWrites++;
    return true;
  }
}
