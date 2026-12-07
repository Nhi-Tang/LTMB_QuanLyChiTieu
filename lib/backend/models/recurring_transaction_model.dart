import 'transaction_model.dart';

/// Chu kỳ lặp của giao dịch định kỳ. [name] được lưu vào database.
enum RecurringFrequency { daily, weekly, monthly, yearly }

/// Giao dịch định kỳ: mẫu giao dịch được app tự ghi vào sổ theo chu kỳ.
///
/// Lần thứ k (tính từ 0) rơi vào [occurrenceAt] (k); [generatedCount] là số lần
/// đã ghi vào sổ, nên lần kế tiếp là `occurrenceAt(generatedCount)`. Tính mỗi lần
/// từ [startDate] (không cộng dồn từ lần trước) để ngày 31 hằng tháng không bị
/// trôi thành ngày 28 sau khi đi qua tháng Hai.
class RecurringTransaction {
  final String id;
  final String? uid;
  final String ledgerId;
  final String title;
  final String category;
  final double amount;
  final bool isExpense;
  final RecurringFrequency frequency;
  final DateTime startDate;
  final int generatedCount;
  final bool isActive;
  final int updatedAt;

  RecurringTransaction({
    required this.id,
    this.uid,
    required this.ledgerId,
    required this.title,
    required this.category,
    required this.amount,
    required this.isExpense,
    required this.frequency,
    required this.startDate,
    this.generatedCount = 0,
    this.isActive = true,
    int? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  /// Ngày giờ của lần thứ [index] (tính từ 0).
  DateTime occurrenceAt(int index) {
    final s = startDate;
    switch (frequency) {
      case RecurringFrequency.daily:
        return DateTime(s.year, s.month, s.day + index, s.hour, s.minute, s.second);
      case RecurringFrequency.weekly:
        return DateTime(s.year, s.month, s.day + 7 * index, s.hour, s.minute, s.second);
      case RecurringFrequency.monthly:
        final firstOfMonth = DateTime(s.year, s.month + index);
        return _clampedDay(firstOfMonth.year, firstOfMonth.month, s);
      case RecurringFrequency.yearly:
        return _clampedDay(s.year + index, s.month, s);
    }
  }

  /// Ngày [start].day của tháng đó; tháng ngắn hơn thì lấy ngày cuối tháng (31 -> 30, 28/29).
  static DateTime _clampedDay(int year, int month, DateTime start) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = start.day <= lastDay ? start.day : lastDay;
    return DateTime(year, month, day, start.hour, start.minute, start.second);
  }

  DateTime get nextDate => occurrenceAt(generatedCount);

  /// Ghi chú người dùng nhập; trống thì tên giao dịch là tên danh mục (giống giao dịch thường).
  String get note {
    final s = title.trim();
    return s == category ? '' : s;
  }

  /// Id cố định cho lần thứ [index] (theo ngày giờ của lần đó, không theo số thứ tự
  /// vì sửa chu kỳ sẽ đếm lại từ 0), để một lần không bao giờ bị ghi hai lần.
  String transactionIdAt(int index) => 'rec_${id}_${occurrenceAt(index).millisecondsSinceEpoch}';

  static bool isGeneratedId(String transactionId) => transactionId.startsWith('rec_');

  TransactionItem transactionAt(int index) => TransactionItem(
        id: transactionIdAt(index),
        title: title,
        category: category,
        amount: amount,
        isExpense: isExpense,
        date: occurrenceAt(index),
        uid: uid,
        ledgerId: ledgerId,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'uid': uid,
        'ledgerId': ledgerId,
        'title': title,
        'category': category,
        'amount': amount,
        'isExpense': isExpense ? 1 : 0,
        'frequency': frequency.name,
        'startDate': startDate.toIso8601String(),
        'generatedCount': generatedCount,
        'isActive': isActive ? 1 : 0,
        'updatedAt': updatedAt,
      };

  factory RecurringTransaction.fromMap(Map<String, dynamic> map) => RecurringTransaction(
        id: map['id'] as String,
        uid: map['uid'] as String?,
        ledgerId: map['ledgerId'] as String,
        title: map['title'] as String? ?? '',
        category: map['category'] as String? ?? 'Khác',
        amount: (map['amount'] as num).toDouble(),
        isExpense: (map['isExpense'] as int? ?? 1) == 1,
        frequency: RecurringFrequency.values.firstWhere(
          (f) => f.name == map['frequency'],
          orElse: () => RecurringFrequency.monthly,
        ),
        startDate: DateTime.tryParse(map['startDate'] as String? ?? '') ?? DateTime.now(),
        generatedCount: map['generatedCount'] as int? ?? 0,
        isActive: (map['isActive'] as int? ?? 1) == 1,
        updatedAt: map['updatedAt'] as int?,
      );

  RecurringTransaction copyWith({
    String? title,
    String? category,
    double? amount,
    RecurringFrequency? frequency,
    DateTime? startDate,
    int? generatedCount,
    bool? isActive,
  }) =>
      RecurringTransaction(
        id: id,
        uid: uid,
        ledgerId: ledgerId,
        title: title ?? this.title,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        isExpense: isExpense,
        frequency: frequency ?? this.frequency,
        startDate: startDate ?? this.startDate,
        generatedCount: generatedCount ?? this.generatedCount,
        isActive: isActive ?? this.isActive,
      );
}
