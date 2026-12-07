import 'package:flutter/material.dart';

import '../../backend/database/db_helper.dart';
import '../../backend/services/category_repository.dart';
import '../../backend/services/daily_reminder_service.dart';
import '../../backend/services/transaction_service.dart';
import '../../main.dart' show AppStartGate;
import '../theme/app_theme.dart';
import 'app_language.dart';

/// Nạp lại các trạng thái đang giữ trong bộ nhớ sau khi dữ liệu bị thay toàn bộ
/// (khôi phục bản sao lưu, xoá toàn bộ dữ liệu).
Future<void> reloadAppState() async {
  const uid = DatabaseHelper.localUid;
  await AppLanguage.instance.load(uid: uid);
  await AppTheme.instance.load();
  // Sổ đang dùng có thể không còn: initActiveLedger tự chuyển về sổ mặc định
  await TransactionService.instance.initActiveLedger(uid);
  await CategoryRepository.instance.loadIconKeys();
  TransactionService.instance.notifyUpdated();
  try {
    await DailyReminderService.instance.scheduleDailyEveningReminder(uid: uid);
  } catch (_) {
    // Không có quyền thông báo thì bỏ qua, không ảnh hưởng dữ liệu
  }
}

/// Dựng lại app từ màn khởi động để mọi màn hình đọc dữ liệu mới.
void restartApp(NavigatorState rootNavigator) {
  rootNavigator.pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AppStartGate()),
    (_) => false,
  );
}
