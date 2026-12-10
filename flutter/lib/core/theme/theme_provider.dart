import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeProvider(this._prefs) {
    // The product defaults to light. Existing installs that still stored the
    // old `system` value are migrated to light on their next launch.
    _themeMode = switch (_prefs.getString(AppConstants.themeKey)) {
      'dark' => ThemeMode.dark,
      _ => ThemeMode.light,
    };
  }

  final SharedPreferences _prefs;
  late ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    final saved = _prefs.setString(AppConstants.themeKey, mode.name);
    notifyListeners();
    await saved;
  }
}
