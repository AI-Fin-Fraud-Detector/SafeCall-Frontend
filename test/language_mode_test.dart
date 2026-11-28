import 'package:flutter_test/flutter_test.dart';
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
}
