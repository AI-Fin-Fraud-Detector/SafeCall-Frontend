import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../di/service_locator.dart';
import 'api_service.dart';

/// The user's language mode: 'en' (default) or 'zh-TW'.
///
/// The server is the source of truth (users.language_mode). The value is cached in
/// SharedPreferences so the STT locale is right before the network answers.
class LanguageMode {
  LanguageMode._();

  static const String en = 'en';
  static const String zhTW = 'zh-TW';
  static const String _prefsKey = 'language_mode';

  static final ValueNotifier<String> current = ValueNotifier<String>(en);

  static bool get isZh => current.value == zhTW;

  /// Speech-recognition locale for the current mode.
  static String get sttLocale => isZh ? 'zh_TW' : 'en_US';

  /// Load the cached value, then refresh from the server (best effort).
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = prefs.getString(_prefsKey) ?? en;
    try {
      final remote = await sl<ApiService>().getLanguageMode();
      await _apply(remote);
    } catch (_) {
      // Offline or not logged in: keep the cached value.
    }
  }

  /// Switch mode on the server, then update the cache.
  static Future<void> set(String mode) async {
    assert(mode == en || mode == zhTW);
    final saved = await sl<ApiService>().setLanguageMode(mode);
    await _apply(saved);
  }

  static Future<void> _apply(String mode) async {
    final normalized = mode == zhTW ? zhTW : en;
    current.value = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, normalized);
  }
}
