import 'package:uuid/uuid.dart';
import '../database/db_helper.dart';
import '../models/recurring_transaction_model.dart';
import '../models/transaction_model.dart';
import 'budget_alert_service.dart';
import 'transaction_service.dart';

/// Tạo, sửa, xoá giao dịch định kỳ và ghi các lần đến hạn vào sổ.
class RecurringService {
  RecurringService._();
  static final RecurringService instance = RecurringService._();

  final DatabaseHelper _db = DatabaseHelper.instance;
  Future<int>? _running;

  Future<List<RecurringTransaction>> list({String? ledgerId}) =>
      _db.getRecurringTransactions(ledgerId: ledgerId);

  Future<int> countActive({String? ledgerId}) async =>
      (await list(ledgerId: ledgerId)).where((r) => r.isActive).length;

  /// Tạo giao dịch định kỳ từ giao dịch người dùng vừa nhập; lần đầu là ngày của [first].
  /// Lần đầu đã đến hạn thì được ghi vào sổ ngay.
  ///
  /// [alreadyRecorded]: [first] là giao dịch đã có trong sổ (bấm "Lặp lại" ở màn chi tiết).
  /// Khi đó không ghi lại nó, cũng không ghi bù các kỳ đã qua: lần tự ghi đầu tiên là kỳ
  /// kế tiếp sau hôm nay.
  Future<RecurringTransaction> createFrom(
    TransactionItem first,
    RecurringFrequency frequency, {
    bool alreadyRecorded = false,
    DateTime? now,
  }) async {
    var rule = RecurringTransaction(
      id: const Uuid().v4(),
      uid: DatabaseHelper.localUid,
      ledgerId: first.ledgerId ?? TransactionService.instance.currentLedgerId,
      title: first.title,
      category: first.category,
      amount: first.amount,
      isExpense: first.isExpense,
      frequency: frequency,
      startDate: first.date,
    );
    if (alreadyRecorded) {
      final today = now ?? DateTime.now();
      var count = 1;
      while (!rule.occurrenceAt(count).isAfter(today)) {
        count++;
      }
      rule = rule.copyWith(generatedCount: count);
    }
    await _db.saveRecurringTransaction(rule);
    await generateDue(now: now);
    TransactionService.instance.notifyUpdated();
    return rule;
  }

  /// Lưu thay đổi. Đổi chu kỳ thì chu kỳ mới bắt đầu từ lần kế tiếp.
  Future<void> update(RecurringTransaction old, {
    required double amount,
    required String title,
    required RecurringFrequency frequency,
  }) async {
    var rule = old.copyWith(amount: amount, title: title);
    if (frequency != old.frequency) {
      rule = rule.copyWith(frequency: frequency, startDate: old.nextDate, generatedCount: 0);
    }
    await _db.saveRecurringTransaction(rule);
  }

  /// Tạm dừng hoặc chạy lại. Chạy lại thì không ghi bù các lần đã qua trong lúc tạm dừng.
  Future<void> setActive(RecurringTransaction rule, bool active, {DateTime? now}) async {
    var updated = rule.copyWith(isActive: active);
    if (active) {
      final today = now ?? DateTime.now();
      final startOfToday = DateTime(today.year, today.month, today.day);
      var count = rule.generatedCount;
      while (rule.occurrenceAt(count).isBefore(startOfToday)) {
        count++;
      }
      updated = updated.copyWith(generatedCount: count);
    }
    await _db.saveRecurringTransaction(updated);
    if (active) await generateDue();
  }

  Future<void> delete(RecurringTransaction rule) => _db.deleteRecurringTransaction(rule.id);

  /// Ghi vào sổ các lần đã đến hạn. Gọi khi mở app và khi quay lại app.
  /// Hai lần gọi chồng nhau thì lần sau chờ lần trước, không ghi trùng.
  Future<int> generateDue({DateTime? now}) {
    final running = _running;
    if (running != null) return running;
    final job = _generate(now);
    _running = job;
    return job.whenComplete(() => _running = null);
  }

  Future<int> _generate(DateTime? now) async {
    final created = await _db.generateDueRecurringTransactions(now: now);
    if (created.isEmpty) return 0;
    // Kiểm tra ngân sách cho từng tháng có giao dịch mới
    final months = {for (final t in created) DateTime(t.date.year, t.date.month)};
    for (final m in months) {
      await BudgetAlertService.instance.checkAndAlertForDate(m, uid: DatabaseHelper.localUid);
    }
    TransactionService.instance.notifyUpdated();
    return created.length;
  }
}
