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

  test('xoá toàn bộ dữ liệu: về như mới cài, giữ hồ sơ', () async {
    final d = await db.database;
    await db.getOrCreateLocalUser();
    final extra = await db.insertLedger(name: 'Sổ phụ', uid: uid);
    await seedLedger(d, extra);
    await seedLedger(d, 'default_$uid');
    await d.insert('categories', {
      'uid': uid, 'name': 'Danh mục tự tạo', 'iconKey': 'star', 'type': 'expense', 'sortOrder': 99,
      'isDefault': 0, 'createdAt': DateTime.now().toIso8601String(), 'updatedAt': DateTime.now().toIso8601String(),
    });
    await d.insert('app_notifications', {
      'id': 'n1', 'uid': uid, 'type': 'x', 'title': 't', 'body': 'b', 'createdAt': DateTime.now().toIso8601String(),
    });

    await db.wipeAllData();

    for (final table in ['transactions', 'budgets', 'budget_alerts', 'savings_goals', 'savings_transactions',
        'pending_transactions', 'app_notifications', 'ledger_categories']) {
      expect(await countWhere(d, table, '1 = 1', []), 0, reason: table);
    }
    final ledgers = await db.getLedgers(uid: uid);
    expect(ledgers.map((l) => l['id']), ['default_$uid']);
    expect(await countWhere(d, 'categories', 'isDefault = 0', []), 0);
    expect(await db.countActiveCategories(),
        DatabaseHelper.defaultExpenseCategories.length + DatabaseHelper.defaultIncomeCategories.length);
    expect(await countWhere(d, 'users', 'uid = ?', [uid]), 1);
  }, skip: !supported);

  test('migration v24: giao dịch chuyển tiền cũ thành chi tiêu / thu nhập', () async {
    final d = await db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    Future<void> insert(String id, int isExpense, String kind, String category) => d.insert('transactions', {
          'id': id, 'title': id, 'category': category, 'amount': 1000, 'is_expense': isExpense,
          'date': DateTime.now().toIso8601String(), 'updatedAt': now, 'uid': uid,
          'ledgerId': 'default_$uid', 'kind': kind, 'transferGroupId': 'g1',
        });
    await insert('mig_out', 1, 'transfer_out', 'Chuyển tiền');
    await insert('mig_internal_out', 1, 'transfer_internal', 'Chuyển tiền');
    await insert('mig_internal_in', 0, 'transfer_internal', 'Chuyển tiền');
    await insert('mig_received', 0, 'received', 'Lương');
    await d.insert('pending_transactions', {
      'id': 'mig_pending', 'uid': uid, 'type': 'unknown', 'amount': 1000, 'bankName': 'MB',
      'occurredAt': DateTime.now().toIso8601String(), 'fingerprint': 'mig_fp', 'status': 'pending',
      'suggestedCategoryId': 'Chuyển tiền', 'suggestionConfidence': 'high',
      'createdAt': DateTime.now().toIso8601String(),
    });

    await DatabaseHelper.migrateRemoveTransfers(d);

    Future<Map<String, Object?>> row(String id) async =>
        (await d.query('transactions', where: 'id = ?', whereArgs: [id])).first;
    expect((await row('mig_out'))['kind'], 'expense');
    expect((await row('mig_internal_out'))['kind'], 'expense');
    expect((await row('mig_internal_in'))['kind'], 'income');
    expect((await row('mig_received'))['kind'], 'income');
    expect((await row('mig_out'))['category'], 'Khác');
    expect((await row('mig_received'))['category'], 'Lương');
    expect((await row('mig_out'))['transferGroupId'], isNull);
    final pending = (await d.query('pending_transactions', where: 'id = ?', whereArgs: ['mig_pending'])).first;
    expect(pending['suggestedCategoryId'], 'Khác');
  }, skip: !supported);
}
