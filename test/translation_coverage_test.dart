import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/frontend/utils/app_texts.dart';
import 'package:quanlychitieu/frontend/utils/app_translations.dart';

/// Đọc toàn bộ mã trong lib/ để kiểm tra mọi câu hiển thị đều có bản dịch:
/// `t()` không tìm thấy câu trong bảng thì giữ nguyên tiếng Việt, lỗi này
/// chỉ lộ ra khi người dùng đổi ngôn ngữ.
void main() {
  final sources = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => (path: f.path, code: f.readAsStringSync()))
      .toList();

  // Chuỗi trong nháy đơn hoặc nháy kép, không chứa nội suy ${...}
  const str = r'''(?:'((?:[^'\\$]|\\.)*)'|"((?:[^"\\$]|\\.)*)")''';
  String unescape(String s) => s.replaceAll(r"\'", "'").replaceAll(r'\"', '"').replaceAll(r'\n', '\n');

  Set<String> collect(RegExp re) {
    final found = <String>{};
    for (final s in sources) {
      for (final m in re.allMatches(s.code)) {
        final v = m.group(1) ?? m.group(2);
        if (v != null && v.isNotEmpty) found.add(unescape(v));
      }
    }
    return found;
  }

  test('mọi câu trong t(...) đều có bản dịch đủ 4 ngôn ngữ', () {
    final used = collect(RegExp(r'(?<![A-Za-z_])t\(\s*' + str));
    expect(used.length, greaterThan(200), reason: 'Không quét được câu nào');
    final missing = used.where((s) => appTexts[s] == null).toList()..sort();
    expect(missing, isEmpty, reason: 'Thiếu bản dịch trong app_texts.dart:\n${missing.join('\n')}');
    final incomplete = appTexts.entries.where((e) => e.value.length != 4).map((e) => e.key).toList();
    expect(incomplete, isEmpty, reason: 'Thiếu ngôn ngữ:\n${incomplete.join('\n')}');
  });

  test('mọi khoá trong AppTranslations.tr(...) có bản dịch riêng cho từng ngôn ngữ', () {
    final keys = collect(RegExp(r'AppTranslations\.tr\(\s*\w+\s*,\s*' + str));
    expect(keys.length, greaterThan(50), reason: 'Không quét được khoá nào');
    final missing = <String>[];
    for (final key in keys) {
      final vi = AppTranslations.tr('Tiếng Việt', key);
      if (vi == key) {
        missing.add('$key (không có khoá)');
        continue;
      }
      for (final lang in ['English (US)', '日本語 (Japanese)', '中文 (Chinese)', '한국어 (Korean)']) {
        if (AppTranslations.tr(lang, key) == vi) missing.add('$key [$lang]');
      }
    }
    missing.sort();
    expect(missing, isEmpty, reason: missing.join('\n'));
  });
}
