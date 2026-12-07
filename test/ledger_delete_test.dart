import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quanlychitieu/backend/database/db_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Chạy với SQLite thật qua FFI: DatabaseHelper tự dùng FFI trên Windows/Linux.
void main() {
  final supported = Platform.isWindows || Platform.isLinux;
  final db = DatabaseHelper.instance;
  const uid = DatabaseHelper.localUid;

  setUpAll(() async {
    if (!supported) return;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Bắt đầu từ database trống
    await deleteDatabase(p.join(await getDatabasesPath(), 'mousey.db'));
  });

  Future<void> seedLedger(Database d, String ledgerId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await d.insert('transactions', {
      'id': 'tx_$ledgerId', 'title': 'Ăn trưa', 'category': 'Ăn uống', 'amount': 45000,
      'is_expense': 1, 'date': DateTime.now().toIso8601String(), 'updatedAt': now,
      'uid': uid, 'ledgerId': ledgerId, 'kind': 'expense',
    });
    await d.insert('budgets', {
      'id': 'budget_$ledgerId', 'uid': uid, 'categoryId': '1', 'amountLimit': 1000000,
      'month': '2026-12', 'ledgerId': ledgerId, 'updatedAt': now,
    });
    await d.insert('budget_alerts', {
      'budgetId': 'budget_$ledgerId', 'month': '2026-12', 'level': 'warning',
      'createdAt': DateTime.now().toIso8601String(), 'uid': uid,
    });
    await d.insert('savings_goals', {
      'id': 'goal_$ledgerId', 'name': 'Du lịch', 'target_amount': 5000000, 'current_amount': 100000,
      'icon': 'plane', 'color': 'blue', 'created_at': DateTime.now().toIso8601String(),
      'updatedAt': now, 'uid': uid, 'ledgerId': ledgerId,
    });
    await d.insert('savings_transactions', {
      'goal_id': 'goal_$ledgerId', 'amount': 100000, 'is_deposit': 1, 'date': DateTime.now().toIso8601String(),
    });
    await d.insert('ledger_categories', {'ledgerId': ledgerId, 'categoryId': 1, 'uid': uid});
  }

  Future<int> countWhere(Database d, String table, String where, List<Object?> args) async =>
      (await d.rawQuery('SELECT COUNT(*) AS c FROM $table WHERE $where', args)).first['c'] as int;

  test('xoá sổ xoá hết dữ liệu của sổ đó, không đụng sổ khác', () async {
    final d = await db.database;
    final keepId = await db.insertLedger(name: 'Sổ giữ lại', uid: uid);
    final dropId = await db.insertLedger(name: 'Sổ du lịch', uid: uid);
    await seedLedger(d, keepId);
    await seedLedger(d, dropId);

    final counts = await db.countLedgerData(dropId);
    expect(counts.transactions, 1);
    expect(counts.budgets, 1);
    expect(counts.savingsGoals, 1);

    await db.deleteLedgerWithData(dropId, uid: uid);

    expect(await db.getLedgerById(dropId, uid: uid), isNull);
    for (final table in ['transactions', 'budgets', 'savings_goals', 'ledger_categories']) {
      expect(await countWhere(d, table, 'ledgerId = ?', [dropId]), 0, reason: table);
      expect(await countWhere(d, table, 'ledgerId = ?', [keepId]), 1, reason: table);
    }
    expect(await countWhere(d, 'savings_transactions', 'goal_id = ?', ['goal_$dropId']), 0);
    expect(await countWhere(d, 'savings_transactions', 'goal_id = ?', ['goal_$keepId']), 1);
    expect(await countWhere(d, 'budget_alerts', 'budgetId = ?', ['budget_$dropId']), 0);
    expect(await countWhere(d, 'budget_alerts', 'budgetId = ?', ['budget_$keepId']), 1);
  }, skip: !supported);

  test('không xoá được sổ mặc định', () async {
    const defaultId = 'default_$uid';
    await db.database; // tạo sổ mặc định khi mở database
    expect(() => db.deleteLedgerWithData(defaultId, uid: uid), throwsStateError);
    expect(await db.getLedgerById(defaultId, uid: uid), isNotNull);
  }, skip: !supported);

  test('đổi tên sổ', () async {
    final id = await db.insertLedger(name: 'Tên cũ', uid: uid);
    await db.renameLedger(id, 'Tên mới', uid: uid);
    expect((await db.getLedgerById(id, uid: uid))!['name'], 'Tên mới');
  }, skip: !supported);
}
