import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/backend/models/transaction_model.dart';
import 'package:quanlychitieu/frontend/utils/transaction_filter.dart';

TransactionItem _tx(String id, DateTime date, {bool expense = true, String category = 'Ăn uống', double amount = 1000, String title = ''}) =>
    TransactionItem(id: id, title: title, category: category, amount: amount, isExpense: expense, date: date);

void main() {
  final now = DateTime(2026, 12, 7, 15, 30);

  group('DayRange.forPreset', () {
    test('tháng này, tháng trước, 3 tháng, năm nay', () {
      final thisMonth = DayRange.forPreset(DatePreset.thisMonth, now)!;
      expect(thisMonth.start, DateTime(2026, 12, 1));
      expect(thisMonth.end, DateTime(2026, 12, 31));

      final lastMonth = DayRange.forPreset(DatePreset.lastMonth, now)!;
      expect(lastMonth.start, DateTime(2026, 11, 1));
      expect(lastMonth.end, DateTime(2026, 11, 30));

      final three = DayRange.forPreset(DatePreset.last3Months, now)!;
      expect(three.start, DateTime(2026, 10, 1));
      expect(three.end, DateTime(2026, 12, 31));

      final year = DayRange.forPreset(DatePreset.thisYear, now)!;
      expect(year.start, DateTime(2026, 1, 1));
      expect(year.end, DateTime(2026, 12, 31));
    });

    test('tháng trước của tháng 1 là tháng 12 năm trước', () {
      final r = DayRange.forPreset(DatePreset.lastMonth, DateTime(2027, 1, 15))!;
      expect(r.start, DateTime(2026, 12, 1));
      expect(r.end, DateTime(2026, 12, 31));
    });

    test('tất cả thời gian và tuỳ chọn không có khoảng sẵn', () {
      expect(DayRange.forPreset(DatePreset.all, now), isNull);
      expect(DayRange.forPreset(DatePreset.custom, now), isNull);
    });
  });

  test('khoảng ngày tính trọn ngày đầu và ngày cuối', () {
    final r = DayRange(DateTime(2026, 12, 1), DateTime(2026, 12, 7));
    expect(r.contains(DateTime(2026, 12, 1, 0, 0)), isTrue);
    expect(r.contains(DateTime(2026, 12, 7, 23, 59)), isTrue);
    expect(r.contains(DateTime(2026, 11, 30, 23, 59)), isFalse);
    expect(r.contains(DateTime(2026, 12, 8)), isFalse);
  });

  group('TransactionFilter', () {
    final items = [
      _tx('a', DateTime(2026, 12, 5), category: 'Ăn uống', amount: 45000, title: 'Phở'),
      _tx('b', DateTime(2026, 12, 6), category: 'Cà phê', amount: 30000),
      _tx('c', DateTime(2026, 11, 20), category: 'Ăn uống', amount: 50000),
      _tx('d', DateTime(2026, 12, 1), expense: false, category: 'Lương', amount: 10000000),
    ];

    test('lọc theo khoảng ngày và danh mục, mới nhất lên đầu', () {
      final f = TransactionFilter(range: DayRange.forPreset(DatePreset.thisMonth, now), category: 'Ăn uống');
      expect(f.apply(items).map((t) => t.id), ['a']);

      final all = const TransactionFilter().apply(items);
      expect(all.map((t) => t.id), ['b', 'a', 'd', 'c']);
    });

    test('lọc theo loại và từ khoá', () {
      expect(const TransactionFilter(type: 'income').apply(items).map((t) => t.id), ['d']);
      expect(const TransactionFilter(query: 'phở').apply(items).map((t) => t.id), ['a']);
      expect(const TransactionFilter(query: 'cà phê').apply(items).map((t) => t.id), ['b']);
    });

    test('danh sách danh mục theo loại và thời gian đang chọn, dùng nhiều nhất lên đầu', () {
      final f = TransactionFilter(type: 'expense', range: DayRange.forPreset(DatePreset.lastMonth, now), category: 'Cà phê');
      expect(f.availableCategories(items), ['Ăn uống']);
      expect(const TransactionFilter(type: 'expense').availableCategories(items), ['Ăn uống', 'Cà phê']);
    });

    test('tổng thu chi của kết quả lọc', () {
      final totals = FilterTotals.of(TransactionFilter(range: DayRange.forPreset(DatePreset.thisMonth, now)).apply(items));
      expect(totals.count, 3);
      expect(totals.expense, 75000);
      expect(totals.income, 10000000);
    });

    test('bỏ qua giao dịch đã xoá', () {
      final deleted = _tx('x', DateTime(2026, 12, 5)).copyWith(isDeleted: true);
      expect(const TransactionFilter().apply([deleted]), isEmpty);
    });
  });

  test('tìm kiếm khớp cả tên danh mục đã dịch', () {
    final items = [_tx('a', DateTime(2026, 12, 5), category: 'Cà phê', title: 'Cà phê')];
    String ja(String c) => c == 'Cà phê' ? 'コーヒー' : c;
    expect(TransactionFilter(query: 'コーヒー').apply(items), isEmpty);
    expect(TransactionFilter(query: 'コーヒー', categoryLabel: ja).apply(items), hasLength(1));
  });

  test('tìm theo số tiền, chấp nhận dấu chấm, phẩy và "đ"', () {
    final items = [
      _tx('a', DateTime(2026, 12, 5), amount: 25000, title: 'Cà phê'),
      _tx('b', DateTime(2026, 12, 6), amount: 125000, title: 'Ăn tối'),
      _tx('c', DateTime(2026, 12, 7), amount: 45000, title: 'Phở 2025'),
    ];
    List<String> ids(String q) => TransactionFilter(query: q).apply(items).map((t) => t.id).toList()..sort();
    expect(ids('25000'), ['a', 'b']);
    expect(ids('25.000'), ['a', 'b']);
    expect(ids('125,000 đ'), ['b']);
    expect(ids('45000'), ['c']);
    // Chữ lẫn số thì vẫn tìm theo nội dung như cũ
    expect(ids('Phở 2025'), ['c']);
    expect(ids('2025'), ['c']);
  });
}
