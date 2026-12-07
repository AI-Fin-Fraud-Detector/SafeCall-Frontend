import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fraud_detect_app/services/language_mode.dart';

void main() {
  tearDown(() => LanguageMode.current.value = LanguageMode.en);

  test('defaults to English', () {
    expect(LanguageMode.current.value, LanguageMode.en);
    expect(LanguageMode.isZh, isFalse);
  });

  test('speech locale follows the mode', () {
    expect(LanguageMode.sttLocale, 'en_US');
    LanguageMode.current.value = LanguageMode.zhTW;
    expect(LanguageMode.isZh, isTrue);
    expect(LanguageMode.sttLocale, 'zh_TW');
  });

  test('clear on logout resets mode and drops the local copy', () async {
    SharedPreferences.setMockInitialValues({'language_mode': 'zh-TW'});
    LanguageMode.current.value = LanguageMode.zhTW;
    await LanguageMode.clear();
    expect(LanguageMode.current.value, LanguageMode.en);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language_mode'), isNull);
  });
}
