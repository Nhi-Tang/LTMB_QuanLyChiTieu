import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/frontend/utils/app_language.dart';

void main() {
  tearDown(() => AppLanguage.instance.value = AppLanguage.defaultLanguage);

  test('mỗi ngôn ngữ trong app có locale riêng, Flutter có bản dịch cho locale đó', () {
    final seen = <String>{};
    for (final lang in AppLanguage.languages) {
      AppLanguage.instance.value = lang;
      final locale = AppLanguage.instance.locale;
      expect(seen.add(locale.languageCode), isTrue, reason: '$lang trùng locale');
      expect(GlobalMaterialLocalizations.delegate.isSupported(locale), isTrue, reason: lang);
      expect(AppLanguage.supportedLocales, contains(locale));
    }
    expect(seen, {'vi', 'en', 'ja', 'zh', 'ko'});
  });

  testWidgets('lịch chọn ngày hiện tiếng Việt khi app dùng Tiếng Việt', (tester) async {
    AppLanguage.instance.value = 'Tiếng Việt';
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      locale: AppLanguage.instance.locale,
      supportedLocales: AppLanguage.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      }),
    ));
    final l10n = MaterialLocalizations.of(ctx);
    expect(l10n.cancelButtonLabel, isNot('Cancel'));
    expect(l10n.formatMonthYear(DateTime(2026, 12)), contains('2026'));
    expect(l10n.formatMonthYear(DateTime(2026, 12)).toLowerCase(), contains('tháng'));
  });
}
