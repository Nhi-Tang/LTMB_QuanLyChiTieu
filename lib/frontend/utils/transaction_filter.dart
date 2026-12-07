import '../../backend/models/transaction_model.dart';

/// Khoảng thời gian có sẵn ở màn "Tất cả giao dịch".
enum DatePreset { all, thisMonth, lastMonth, last3Months, thisYear, custom }

/// Khoảng ngày (tính trọn ngày đầu và ngày cuối).
class DayRange {
  final DateTime start;
  final DateTime end;
  const DayRange(this.start, this.end);

  bool contains(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(DateTime(start.year, start.month, start.day)) &&
        !day.isAfter(DateTime(end.year, end.month, end.day));
  }

  /// Khoảng ngày của một lựa chọn có sẵn, tính theo [now]. `all` và `custom` trả về null.
  static DayRange? forPreset(DatePreset preset, DateTime now) {
    switch (preset) {
      case DatePreset.thisMonth:
        return DayRange(DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 0));
      case DatePreset.lastMonth:
        return DayRange(DateTime(now.year, now.month - 1, 1), DateTime(now.year, now.month, 0));
      case DatePreset.last3Months:
        // Tháng này và 2 tháng trước đó
        return DayRange(DateTime(now.year, now.month - 2, 1), DateTime(now.year, now.month + 1, 0));
      case DatePreset.thisYear:
        return DayRange(DateTime(now.year, 1, 1), DateTime(now.year, 12, 31));
      case DatePreset.all:
      case DatePreset.custom:
        return null;
    }
  }
}

/// Điều kiện lọc giao dịch: loại (thu/chi), từ khoá, khoảng ngày, danh mục.
class TransactionFilter {
  /// 'all' | 'expense' | 'income'
  final String type;
  final String query;
  final DayRange? range;

  /// null = mọi danh mục
  final String? category;

  /// Tên danh mục theo ngôn ngữ đang dùng, để tìm kiếm khớp cả bản dịch.
  final String Function(String category)? categoryLabel;

  const TransactionFilter({this.type = 'all', this.query = '', this.range, this.category, this.categoryLabel});

  bool get hasExtraFilters => range != null || category != null;

  bool matches(TransactionItem t) {
    if (t.isDeleted) return false;
    if (type == 'expense' && !t.isExpense) return false;
    if (type == 'income' && t.isExpense) return false;
    if (range != null && !range!.contains(t.date)) return false;
    if (category != null && t.category != category) return false;
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final texts = [t.title, t.category, if (categoryLabel != null) categoryLabel!(t.category)];
      if (!texts.any((s) => s.toLowerCase().contains(q)) && !_amountMatches(t.amount, q)) return false;
    }
    return true;
  }

  /// Gõ số tiền ("25000", "25.000", "25,000 đ") thì tìm giao dịch có số tiền chứa dãy số đó.
  static bool _amountMatches(double amount, String query) {
    if (!RegExp(r'^[\d.,\s]+(đ|d|vnd)?$').hasMatch(query)) return false;
    final digits = query.replaceAll(RegExp(r'\D'), '');
    return digits.isNotEmpty && amount.round().toString().contains(digits);
  }

  /// Giao dịch khớp điều kiện, mới nhất lên đầu.
  List<TransactionItem> apply(List<TransactionItem> items) =>
      items.where(matches).toList()..sort((a, b) => b.date.compareTo(a.date));

  /// Các danh mục có trong giao dịch đúng loại và khoảng ngày đang chọn (bỏ qua danh mục và từ khoá),
  /// dùng làm danh sách chọn danh mục. Danh mục dùng nhiều nhất lên đầu.
  List<String> availableCategories(List<TransactionItem> items) {
    final base = TransactionFilter(type: type, range: range);
    final counts = <String, int>{};
    for (final t in items) {
      if (base.matches(t)) counts[t.category] = (counts[t.category] ?? 0) + 1;
    }
    return counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
  }
}

/// Tổng thu, tổng chi của danh sách đã lọc.
class FilterTotals {
  final int count;
  final double expense;
  final double income;
  const FilterTotals(this.count, this.expense, this.income);

  factory FilterTotals.of(List<TransactionItem> items) {
    double expense = 0, income = 0;
    for (final t in items) {
      if (t.isExpense) {
        expense += t.amount;
      } else {
        income += t.amount;
      }
    }
    return FilterTotals(items.length, expense, income);
  }
}
