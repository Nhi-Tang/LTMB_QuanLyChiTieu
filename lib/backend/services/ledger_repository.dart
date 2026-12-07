import '../database/db_helper.dart';
import 'transaction_service.dart';
import '../../frontend/utils/app_language.dart';

class LedgerRepository {
  static final LedgerRepository instance = LedgerRepository._init();
  LedgerRepository._init();

  static const int maxNameLength = 40;

  /// Kiểm tra tên sổ: không rỗng, không trùng sổ khác (không phân biệt hoa thường).
  /// Ném Exception với câu đã dịch để hiện cho người dùng.
  Future<String> _validateName(String name, {required String uid, String? exceptLedgerId}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw Exception(AppLanguage.instance.t('Vui lòng nhập tên sổ sách!'));
    }
    final existingLedgers = await DatabaseHelper.instance.getLedgers(uid: uid);
    final duplicate = existingLedgers.any((l) =>
        l['id'] != exceptLedgerId &&
        l['name'].toString().trim().toLowerCase() == trimmed.toLowerCase());
    if (duplicate) {
      throw Exception(AppLanguage.instance.t('Tên sổ sách này đã tồn tại!'));
    }
    return trimmed;
  }

  Future<String> createLedger({required String name, required String uid}) async {
    final trimmed = await _validateName(name, uid: uid);
    final newId = await DatabaseHelper.instance.insertLedger(name: trimmed, uid: uid);
    // Sổ vừa tạo thành sổ đang dùng
    await TransactionService.instance.setCurrentLedgerId(newId, uid: uid);
    return newId;
  }

  Future<void> renameLedger({required String ledgerId, required String name, required String uid}) async {
    final trimmed = await _validateName(name, uid: uid, exceptLedgerId: ledgerId);
    await DatabaseHelper.instance.renameLedger(ledgerId, trimmed, uid: uid);
  }

  /// Xoá sổ và toàn bộ dữ liệu của nó. Nếu đang dùng sổ này thì chuyển về sổ mặc định.
  Future<void> deleteLedger({required String ledgerId, required String uid}) async {
    final ledger = await DatabaseHelper.instance.getLedgerById(ledgerId, uid: uid);
    if (ledger == null) return;
    if ((ledger['isDefault'] as int? ?? 0) == 1) {
      throw Exception(AppLanguage.instance.t('Không thể xoá sổ mặc định.'));
    }

    final wasActive = TransactionService.instance.currentLedgerId == ledgerId;
    await DatabaseHelper.instance.deleteLedgerWithData(ledgerId, uid: uid);

    if (wasActive) {
      // initActiveLedger thấy sổ đã lưu không còn nên tự chuyển về sổ mặc định
      await TransactionService.instance.initActiveLedger(uid);
    }
    TransactionService.instance.notifyUpdated();
  }
}
