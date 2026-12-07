import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../di/service_locator.dart';
import 'api_service.dart';

/// The user's language mode: 'en' (default) or 'zh-TW'.
///
/// The server is the source of truth (users.language_mode). A local copy in
/// SharedPreferences is used until the server answers, and is cleared on logout.
class LanguageMode {
  LanguageMode._();

  static const String en = 'en';
  static const String zhTW = 'zh-TW';
  static const String _prefsKey = 'language_mode';

  static final ValueNotifier<String> current = ValueNotifier<String>(en);

  static bool get isZh => current.value == zhTW;

  /// Speech-recognition locale for the current mode.
  static String get sttLocale => isZh ? 'zh_TW' : 'en_US';

  /// Called after login or session restore: show the local copy, then take the server value.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = _normalize(prefs.getString(_prefsKey));
    try {
      final remote = await sl<ApiService>().getLanguageMode();
      await _apply(remote);
    } catch (_) {
      // Offline or request failed: keep the local copy.
    }
  }

  /// Switch mode on the server, then update the local copy.
  static Future<void> set(String mode) async {
    assert(mode == en || mode == zhTW);
    final saved = await sl<ApiService>().setLanguageMode(mode);
    await _apply(saved);
  }

  /// Called on logout: forget the mode so the next login starts from the server value.
  static Future<void> clear() async {
    current.value = en;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  static String _normalize(String? mode) => mode == zhTW ? zhTW : en;

  static Future<void> _apply(String mode) async {
    final normalized = _normalize(mode);
    current.value = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, normalized);
  }
}
