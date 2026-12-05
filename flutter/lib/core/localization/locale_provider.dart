import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';

class LocaleProvider extends ChangeNotifier with WidgetsBindingObserver {
  LocaleProvider(this._prefs) {
    _localeOverride = switch (_prefs.getString(AppConstants.localeKey)) {
      'en' => const Locale('en'),
      'ar' => const Locale('ar'),
      _ => null,
    };
    final binding = WidgetsBinding.instance;
    _deviceLocale = _resolveDeviceLocale(binding.platformDispatcher.locales);
    binding.addObserver(this);
  }

  final SharedPreferences _prefs;
  late Locale _deviceLocale;
  Locale? _localeOverride;

  Locale get locale => _localeOverride ?? _deviceLocale;
  Locale? get localeOverride => _localeOverride;

  bool get isRtl => locale.languageCode == 'ar';

  static Locale _resolveDeviceLocale(List<Locale>? locales) =>
      basicLocaleListResolution(locales, L10n.supportedLocales);

  @override
  void didChangeLocales(List<Locale>? locales) {
    final previous = locale;
    _deviceLocale = _resolveDeviceLocale(locales);
    if (locale != previous) notifyListeners();
  }

  Future<void> setLocale(Locale? locale) async {
    if (_localeOverride == locale) return;
    _localeOverride = locale;
    final saved = locale == null
        ? _prefs.remove(AppConstants.localeKey)
        : _prefs.setString(AppConstants.localeKey, locale.languageCode);
    notifyListeners();
    await saved;
  }

  Future<void> setArabic(bool arabic) {
    return setLocale(arabic ? const Locale('ar') : const Locale('en'));
  }

  Future<void> toggle() {
    return setArabic(!isRtl);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
