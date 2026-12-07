import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quanlychitieu/backend/database/db_helper.dart';
import 'package:quanlychitieu/backend/models/recurring_transaction_model.dart';
import 'package:quanlychitieu/backend/models/transaction_model.dart';
import 'package:quanlychitieu/backend/services/recurring_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

RecurringTransaction _rule(RecurringFrequency f, DateTime start, {String id = 'r1', int count = 0, bool active = true}) =>
    RecurringTransaction(
      id: id,
      uid: DatabaseHelper.localUid,
      ledgerId: 'default_${DatabaseHelper.localUid}',
      title: 'Tiền nhà',
      category: 'Nhà cửa',
      amount: 3000000,
      isExpense: true,
      frequency: f,
      startDate: start,
      generatedCount: count,
      isActive: active,
    );

void main() {
  group('lịch lặp', () {
    test('hằng tháng ngày 31: tháng ngắn lấy ngày cuối tháng, không trôi về 28', () {
      final r = _rule(RecurringFrequency.monthly, DateTime(2026, 1, 31, 9));
      expect(r.occurrenceAt(1), DateTime(2026, 2, 28, 9));
      expect(r.occurrenceAt(2), DateTime(2026, 3, 31, 9));
      expect(r.occurrenceAt(3), DateTime(2026, 4, 30, 9));
      expect(r.occurrenceAt(12), DateTime(2027, 1, 31, 9));
    });

    test('hằng năm 29/2 rơi vào 28/2 năm không nhuận', () {
      final r = _rule(RecurringFrequency.yearly, DateTime(2024, 2, 29));
      expect(r.occurrenceAt(1), DateTime(2025, 2, 28));
      expect(r.occurrenceAt(4), DateTime(2028, 2, 29));
    });

    test('hằng ngày và hằng tuần qua tháng, qua năm', () {
      expect(_rule(RecurringFrequency.daily, DateTime(2026, 12, 30)).occurrenceAt(3), DateTime(2027, 1, 2));
      expect(_rule(RecurringFrequency.weekly, DateTime(2026, 12, 28)).occurrenceAt(1), DateTime(2027, 1, 4));
    });

    test('ghi chú trống khi tên là tên danh mục; id mỗi lần khác nhau và cố định', () {
      final r = _rule(RecurringFrequency.monthly, DateTime(2026, 1, 1));
      expect(r.copyWith(title: 'Nhà cửa').note, '');
      expect(r.note, 'Tiền nhà');
      expect(r.transactionIdAt(0), isNot(r.transactionIdAt(1)));
      expect(r.transactionIdAt(1), r.transactionIdAt(1));
      expect(RecurringTransaction.isGeneratedId(r.transactionIdAt(0)), isTrue);
    });
  });

  group('ghi vào sổ (SQLite thật)', () {
    final supported = Platform.isWindows || Platform.isLinux;
    final db = DatabaseHelper.instance;

    setUpAll(() async {
      if (!supported) return;
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await deleteDatabase(p.join(await getDatabasesPath(), 'mousey.db'));
    });

    Future<List<Map<String, Object?>>> recTxs() async =>
        (await db.database).query('transactions', where: "id LIKE 'rec_%'", orderBy: 'date');

    test('ghi bù các lần đã lỡ, chạy lại không ghi trùng', () async {
      await db.saveRecurringTransaction(_rule(RecurringFrequency.monthly, DateTime(2026, 10, 5, 8)));
      final now = DateTime(2026, 12, 7);

      final first = await db.generateDueRecurringTransactions(now: now);
      expect(first.map((t) => t.date), [DateTime(2026, 10, 5, 8), DateTime(2026, 11, 5, 8), DateTime(2026, 12, 5, 8)]);
      expect(await db.generateDueRecurringTransactions(now: now), isEmpty);

      final rows = await recTxs();
      expect(rows, hasLength(3));
      expect(rows.first['ledgerId'], 'default_${DatabaseHelper.localUid}');
      expect(rows.first['is_expense'], 1);
      expect((await db.getRecurringTransactions()).single.nextDate, DateTime(2027, 1, 5, 8));
    }, skip: !supported);

    test('giao dịch tự ghi mà người dùng đã xoá thì không bị ghi lại', () async {
      final rows = await recTxs();
      await db.deleteTransaction(rows.last['id'] as String);
      // Đặt lại bộ đếm như thể chưa ghi lần tháng 12
      final rule = (await db.getRecurringTransactions()).single;
      await db.saveRecurringTransaction(rule.copyWith(generatedCount: 2));
      expect(await db.generateDueRecurringTransactions(now: DateTime(2026, 12, 7)), isEmpty);
    }, skip: !supported);

    test('khoản tạm dừng không ghi; xoá khoản định kỳ giữ lại giao dịch đã ghi', () async {
      final rule = (await db.getRecurringTransactions()).single;
      await db.saveRecurringTransaction(rule.copyWith(isActive: false));
      expect(await db.generateDueRecurringTransactions(now: DateTime(2027, 6, 1)), isEmpty);

      await db.deleteRecurringTransaction(rule.id);
      expect(await db.getRecurringTransactions(), isEmpty);
      expect(await recTxs(), hasLength(3));
    }, skip: !supported);

    test('giới hạn số lần ghi bù trong một lượt', () async {
      await db.saveRecurringTransaction(_rule(RecurringFrequency.daily, DateTime(2020, 1, 1), id: 'r2'));
      final created = await db.generateDueRecurringTransactions(now: DateTime(2026, 12, 7));
      expect(created, hasLength(DatabaseHelper.maxRecurringCatchUp));
      await db.deleteRecurringTransaction('r2');
    }, skip: !supported);

    test('lặp lại giao dịch đã có: không ghi lại nó, không ghi bù, bắt đầu từ kỳ sau hôm nay', () async {
      final before = (await recTxs()).length;
      final rule = await RecurringService.instance.createFrom(
        TransactionItem(
          id: 'tx_old', title: 'Internet', category: 'Hoá đơn', amount: 250000,
          isExpense: true, date: DateTime(2026, 9, 10, 20), ledgerId: 'default_${DatabaseHelper.localUid}',
        ),
        RecurringFrequency.monthly,
        alreadyRecorded: true,
        now: DateTime(2026, 12, 7),
      );
      expect(rule.nextDate, DateTime(2026, 12, 10, 20));
      expect(await recTxs(), hasLength(before));
      await db.deleteRecurringTransaction(rule.id);
    }, skip: !supported);

    test('xoá sổ thì xoá luôn giao dịch định kỳ của sổ đó', () async {
      final ledgerId = await db.insertLedger(name: 'Sổ phụ', uid: DatabaseHelper.localUid);
      await db.saveRecurringTransaction(RecurringTransaction(
        id: 'r3', uid: DatabaseHelper.localUid, ledgerId: ledgerId, title: 'Net', category: 'Hoá đơn',
        amount: 200000, isExpense: true, frequency: RecurringFrequency.monthly, startDate: DateTime(2027, 1, 1),
      ));
      await db.deleteLedgerWithData(ledgerId);
      expect(await db.getRecurringTransactions(ledgerId: ledgerId), isEmpty);
    }, skip: !supported);
  });
}
