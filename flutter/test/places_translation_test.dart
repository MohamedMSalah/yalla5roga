import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/discover/data/models/suggested_place_model.dart';

void main() {
  test('place details use the selected language and support older APIs', () {
    const ar = L10n(Locale('ar'));
    const en = L10n(Locale('en'));
    final place = SuggestedPlaceModel.fromJson({
      'description_ar': 'متحف في أسوان',
      'description_en': 'A museum in Aswan',
    });
    expect(place.localizedDescription(ar), 'متحف في أسوان');
    expect(place.localizedDescription(en), 'A museum in Aswan');
    final legacy = SuggestedPlaceModel.fromJson({'description': 'Museum'});
    expect(legacy.localizedDescription(ar), 'Museum');
  });
}
