import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeProvider(this._prefs) {
    _themeMode = switch (_prefs.getString(AppConstants.themeKey)) {
      'system' => ThemeMode.system,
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
