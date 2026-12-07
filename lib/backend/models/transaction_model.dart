class TransactionItem {
  final String id;
  final String title;
  final String category;
  final double amount;
  final bool isExpense;
  final DateTime date;
  final int updatedAt;
  final bool isDeleted;
  final bool isSynced;
  final String? uid;
  final String? ledgerId;

  TransactionItem({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.isExpense,
    required this.date,
    int? updatedAt,
    this.isDeleted = false,
    this.isSynced = false,
    this.uid,
    this.ledgerId,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  /// Sổ chỉ có chi tiêu và thu nhập: loại giao dịch suy ra từ [isExpense].
  /// Vẫn ghi vào cột `kind` để dữ liệu cũ và bản sao lưu đọc được.
  String get kind => isExpense ? 'expense' : 'income';

  /// Ghi chú người dùng tự nhập. Khi không nhập, app lưu tên danh mục
  /// (tiếng Việt) vào [title]; trường hợp đó coi như không có ghi chú để
  /// khi hiển thị thì dùng tên danh mục đã dịch theo ngôn ngữ hiện tại.
  String get note {
    final s = title.trim();
    return s == category ? '' : s;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'category': category,
      'amount': amount,
      'is_expense': isExpense ? 1 : 0,
      'date': date.toIso8601String(),
      'updatedAt': updatedAt,
      'isDeleted': isDeleted ? 1 : 0,
      'isSynced': isSynced ? 1 : 0,
      'uid': uid,
      'ledgerId': ledgerId ?? 'Sổ cá nhân 1',
      'kind': kind,
    };
  }

  /// Cột `kind` cũ (kể cả loại chuyển tiền đã bỏ) không còn dùng: chiều tiền lấy từ `is_expense`.
  factory TransactionItem.fromMap(Map<String, dynamic> map) {
    return TransactionItem(
      id: map['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: map['title'] as String? ?? '',
      category: map['category'] as String? ?? 'Khác',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      isExpense: (map['is_expense'] as int? ?? 1) == 1,
      date: DateTime.tryParse(map['date'] as String? ?? '') ?? DateTime.now(),
      updatedAt: map['updatedAt'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      isDeleted: (map['isDeleted'] as int? ?? 0) == 1,
      isSynced: (map['isSynced'] as int? ?? 0) == 1,
      uid: map['uid'] as String?,
      ledgerId: map['ledgerId'] as String? ?? 'Sổ cá nhân 1',
    );
  }

  TransactionItem copyWith({
    String? id,
    String? title,
    String? category,
    double? amount,
    bool? isExpense,
    DateTime? date,
    int? updatedAt,
    bool? isDeleted,
    bool? isSynced,
    String? uid,
    String? ledgerId,
  }) {
    return TransactionItem(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      isExpense: isExpense ?? this.isExpense,
      date: date ?? this.date,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      isDeleted: isDeleted ?? this.isDeleted,
      isSynced: isSynced ?? this.isSynced,
      uid: uid ?? this.uid,
      ledgerId: ledgerId ?? this.ledgerId,
    );
  }
}
