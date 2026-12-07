import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/frontend/utils/app_translations.dart';

void main() {
  test('tên mặc định lưu ở ngôn ngữ nào cũng được nhận ra', () {
    for (final n in ['Người dùng', 'User', 'ユーザー', '用户', '사용자']) {
      expect(AppTranslations.isDefaultUserName(n), isTrue, reason: n);
    }
    expect(AppTranslations.isDefaultUserName('Nhi'), isFalse);
  });

  test('sổ mặc định hiện theo ngôn ngữ, sổ tự đặt tên giữ nguyên', () {
    expect(AppTranslations.trLedger('한국어 (Korean)', 'Sổ cá nhân 1'), '개인 장부 1');
    expect(AppTranslations.trLedger('Tiếng Việt', 'Personal book 1'), 'Sổ cá nhân 1');
    expect(AppTranslations.trLedger('English (US)', 'Sổ du lịch'), 'Sổ du lịch');
  });
}
