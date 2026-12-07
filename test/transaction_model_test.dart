import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/backend/models/transaction_model.dart';

Map<String, dynamic> _row({required int isExpense, String? kind, String category = 'Lương'}) => {
      'id': '1',
      'title': category,
      'category': category,
      'amount': 1000,
      'is_expense': isExpense,
      'date': '2026-10-01T00:00:00.000',
      'kind': kind,
    };

void main() {
  test('loại giao dịch luôn theo is_expense, bỏ qua cột kind lệch', () {
    expect(TransactionItem.fromMap(_row(isExpense: 0, kind: 'expense')).kind, 'income');
    expect(TransactionItem.fromMap(_row(isExpense: 1, kind: 'income', category: 'Ăn uống')).kind, 'expense');
  });

  test('loại chuyển tiền cũ đọc thành chi tiêu / thu nhập', () {
    expect(TransactionItem.fromMap(_row(isExpense: 0, kind: 'received')).kind, 'income');
    expect(TransactionItem.fromMap(_row(isExpense: 1, kind: 'transfer_out')).kind, 'expense');
    expect(TransactionItem.fromMap(_row(isExpense: 1, kind: 'transfer_internal')).kind, 'expense');
    expect(TransactionItem.fromMap(_row(isExpense: 0, kind: 'transfer_internal')).kind, 'income');
  });

  test('thiếu kind thì suy từ is_expense', () {
    expect(TransactionItem.fromMap(_row(isExpense: 0)).kind, 'income');
    expect(TransactionItem.fromMap(_row(isExpense: 1, category: 'Ăn uống')).kind, 'expense');
  });

  test('ghi kind đúng với chiều tiền', () {
    final item = TransactionItem.fromMap(_row(isExpense: 1, kind: 'transfer_out'));
    expect(item.toMap()['kind'], 'expense');
    expect(item.copyWith(isExpense: false).kind, 'income');
  });

  test('note bỏ qua tên danh mục mà app tự điền khi không có ghi chú', () {
    TransactionItem tx(String title) => TransactionItem(
        id: '1', title: title, category: 'Cà phê', amount: 1, isExpense: true, date: DateTime(2026));
    expect(tx('Cà phê').note, '');
    expect(tx(' ').note, '');
    expect(tx('Highlands').note, 'Highlands');
  });
}
