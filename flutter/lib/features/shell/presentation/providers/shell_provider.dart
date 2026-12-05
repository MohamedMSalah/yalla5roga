import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';

class ShellProvider extends ChangeNotifier {
  int _index = 0;
  ({SuggestedPlace place, String? brandId})? _discoverReveal;

  void revealPlace(SuggestedPlace place, {String? brandId}) {
    _discoverReveal = (place: place, brandId: brandId);
    openDiscover();
  }

  ({SuggestedPlace place, String? brandId})? takeDiscoverReveal() {
    final pending = _discoverReveal;
    _discoverReveal = null;
    return pending;
  }

  int get index => _index;

  void setIndex(int value) {
    if (_index == value) return;
    _index = value;
    notifyListeners();
  }

  void openGroups() => setIndex(1);

  void openOutings() => setIndex(2);

  void openDiscover() => setIndex(3);
}
