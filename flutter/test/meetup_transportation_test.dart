import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/smart_meetup/data/models/meetup_transportation_model.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_transportation.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_transportation_row.dart';

const MeetupTransportationRequest _request = (
  sessionId: 'session',
  calculationId: 'calculation',
  placeId: 'place',
  inputVersion: 3,
);

void main() {
  test('discards a route whose availability flags disagree', () {
    final options = MeetupTransportationModel.fromJson({
      'placeId': 'place',
      'inputVersion': 3,
      'options': [
        {
          'mode': 'CAR',
          'availability': 'AVAILABLE',
          'isAvailable': false,
          'durationSeconds': 20,
          'distanceMeters': 900,
          'isBest': true,
        },
      ],
    }, _request);

    expect(options, isEmpty);
  });

  testWidgets('shows the fastest available route before unavailable modes', (
    tester,
  ) async {
    final options = MeetupTransportationModel.fromJson({
      'placeId': 'place',
      'inputVersion': 3,
      'options': [
        {
          'mode': 'METRO',
          'availability': 'UNSUPPORTED',
          'isAvailable': false,
          'durationSeconds': null,
          'distanceMeters': null,
          'isBest': false,
        },
        {
          'mode': 'WALKING',
          'availability': 'AVAILABLE',
          'isAvailable': true,
          'durationSeconds': 900,
          'distanceMeters': 1200,
          'isBest': false,
        },
        {
          'mode': 'CAR',
          'availability': 'AVAILABLE',
          'isAvailable': true,
          'durationSeconds': 180,
          'distanceMeters': 1500,
          'isBest': true,
        },
      ],
    }, _request);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [L10n.delegate],
        home: Scaffold(
          body: ListView(
            children: [
              for (final option in options)
                MeetupTransportationRow(option: option),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rows = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(rows.map((row) => (row.title! as Wrap).children.first), [
      isA<Text>().having((text) => text.data, 'name', 'Car'),
      isA<Text>().having((text) => text.data, 'name', 'Walking'),
      isA<Text>().having((text) => text.data, 'name', 'Metro'),
    ]);
    expect(find.text('3 min · 1.5 km'), findsOneWidget);
    expect(find.text('Routing data unavailable'), findsOneWidget);
    expect(find.byType(MeetupTransportationBestChip), findsOneWidget);
    expect(find.byIcon(Icons.star), findsNothing);
  });
}
