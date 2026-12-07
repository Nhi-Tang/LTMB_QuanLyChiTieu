import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../backend/models/transaction_model.dart';
import 'app_translations.dart';

/// Ngôn ngữ hiện tại của toàn app. Mọi màn hình, dialog và service đọc từ đây
/// để khi đổi ngôn ngữ thì tất cả cùng đổi theo.
class AppLanguage extends ValueNotifier<String> {
  AppLanguage._() : super(defaultLanguage);

  static final AppLanguage instance = AppLanguage._();

  static const String defaultLanguage = 'Tiếng Việt';
  static const List<String> languages = [
    'Tiếng Việt',
    'English (US)',
    '日本語 (Japanese)',
    '中文 (Chinese)',
    '한국어 (Korean)',
  ];

  /// Locale tương ứng từng ngôn ngữ, để lịch, đồng hồ chọn giờ, nút OK/Huỷ... của Flutter
  /// hiện đúng ngôn ngữ đang chọn trong app.
  static const Map<String, Locale> _locales = {
    'Tiếng Việt': Locale('vi'),
    'English (US)': Locale('en', 'US'),
    '日本語 (Japanese)': Locale('ja'),
    '中文 (Chinese)': Locale('zh'),
    '한국어 (Korean)': Locale('ko'),
  };

  static List<Locale> get supportedLocales => _locales.values.toList();

  Locale get locale => _locales[value] ?? const Locale('vi');

  static const String _globalKey = 'mousey_language';
  static String _userKey(String uid) => 'mousey_language_$uid';

  /// Đọc ngôn ngữ đã lưu (ưu tiên theo từng user, sau đó là ngôn ngữ chung).
  Future<void> load({String? uid}) async {
    final prefs = await SharedPreferences.getInstance();
    value = (uid != null ? prefs.getString(_userKey(uid)) : null) ??
        prefs.getString(_globalKey) ??
        defaultLanguage;
  }

  Future<void> change(String lang, {String? uid}) async {
    value = lang;
    final prefs = await SharedPreferences.getInstance();
    if (uid != null) await prefs.setString(_userKey(uid), lang);
    await prefs.setString(_globalKey, lang);
  }

  /// Dịch một câu tiếng Việt sang ngôn ngữ hiện tại (dùng ở service/model).
  String t(String viText, [Map<String, Object?>? params]) =>
      AppTranslations.text(value, viText, params);
}

extension AppLanguageContext on BuildContext {
  String get lang => AppLanguage.instance.value;

  /// Dịch một câu tiếng Việt sang ngôn ngữ hiện tại.
  /// Tham số dạng `{name}` trong câu được thay bằng giá trị trong [params].
  String t(String viText, [Map<String, Object?>? params]) =>
      AppTranslations.text(AppLanguage.instance.value, viText, params);

  /// Tên danh mục (lưu bằng tiếng Việt) theo ngôn ngữ hiện tại.
  String tCategory(String category) =>
      AppTranslations.trCategory(AppLanguage.instance.value, category);

  /// Tên hiển thị của giao dịch: ghi chú người dùng nhập, nếu không có thì
  /// là tên danh mục theo ngôn ngữ hiện tại.
  String tTitle(TransactionItem tx) =>
      tx.note.isNotEmpty ? tx.note : tCategory(tx.category);

  /// Tên người dùng: tên mặc định ("Người dùng", lưu theo ngôn ngữ lúc tạo hồ sơ)
  /// hiện theo ngôn ngữ hiện tại; tên người dùng tự đặt giữ nguyên.
  String tUserName(String name) =>
      AppTranslations.isDefaultUserName(name) ? t('Người dùng') : name;

  /// Tên sổ: sổ mặc định hiện theo ngôn ngữ hiện tại, sổ người dùng tự đặt tên giữ nguyên.
  String tLedger(String name) =>
      AppTranslations.trLedger(AppLanguage.instance.value, name);
}
