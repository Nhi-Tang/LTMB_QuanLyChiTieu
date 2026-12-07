import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../backend/database/db_helper.dart';
import '../../../backend/services/backup_service.dart';
import '../../../backend/services/category_repository.dart';
import '../../../backend/services/daily_reminder_service.dart';
import '../../../backend/services/transaction_service.dart';
import '../../../main.dart' show AppStartGate;
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_language.dart';
import '../app_alert_dialog.dart';

/// Bottom sheet tạo bản sao lưu toàn bộ dữ liệu và khôi phục từ file sao lưu.
class BackupRestoreSheet extends StatefulWidget {
  const BackupRestoreSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BackupRestoreSheet(),
    );
  }

  @override
  State<BackupRestoreSheet> createState() => _BackupRestoreSheetState();
}

class _BackupRestoreSheetState extends State<BackupRestoreSheet> {
  /// 'backup' hoặc 'restore' khi đang chạy, null khi rảnh
  String? _busy;

  String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  void _showError(Object e) {
    if (!mounted) return;
    final message = e is BackupException
        ? context.t(e.message)
        : context.t('Đã có lỗi xảy ra: {e}', {'e': e});
    showAppAlertDialog(context: context, title: context.t('Lỗi'), message: message, isSuccess: false);
  }

  // ---------------------------------------------------------------------------
  // Sao lưu
  // ---------------------------------------------------------------------------

  Future<void> _handleBackup() async {
    setState(() => _busy = 'backup');
    String? path;
    try {
      path = await BackupService.createBackupFile();
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    if (path == null || !mounted) return;
    await _showBackupReadyDialog(path);
  }

  Future<void> _showBackupReadyDialog(String path) async {
    final fileName = p.basename(path);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: AppColors.teal, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(ctx.t('Đã tạo bản sao lưu'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fileName, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              ctx.t('Hãy lưu file này ra ngoài app (Google Drive, email, Zalo...) để không mất khi gỡ app hoặc đổi máy.'),
              style: TextStyle(fontSize: 13, color: AppColors.grey500),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.save_alt_rounded),
            label: Text(ctx.t('Lưu vào máy')),
            onPressed: () async {
              Navigator.pop(ctx);
              await _saveToDevice(path);
            },
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: AppColors.onTeal,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.share_rounded),
            label: Text(ctx.t('Chia sẻ')),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await BackupService.shareBackupFile(path);
              } catch (e) {
                _showError(e);
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _saveToDevice(String path) async {
    final dialogTitle = context.t('Lưu bản sao lưu');
    try {
      final bytes = await File(path).readAsBytes();
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: p.basename(path),
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        bytes: bytes,
      );
      if (saved == null || !mounted) return; // người dùng huỷ
      // Trên desktop plugin chỉ trả đường dẫn, phải tự ghi file
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(saved).writeAsBytes(bytes, flush: true);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.t('Đã lưu bản sao lưu'))),
      );
    } catch (e) {
      _showError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // Khôi phục
  // ---------------------------------------------------------------------------

  Future<void> _handleRestore() async {
    final FilePickerResult? picked;
    try {
      // Một số máy Android không nhận đuôi .zip khi lọc, nên cho chọn mọi file rồi tự kiểm tra
      picked = await FilePicker.platform.pickFiles(type: FileType.any);
    } catch (e) {
      _showError(e);
      return;
    }
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;

    setState(() => _busy = 'restore');
    BackupPreview? preview;
    try {
      preview = await BackupService.inspectBackupFile(path);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    if (preview == null || !mounted) return;

    final confirmed = await _confirmRestore(preview);
    if (confirmed != true || !mounted) return;

    setState(() => _busy = 'restore');
    try {
      await BackupService.restore(preview);
      await _reloadAppState();
    } catch (e) {
      if (mounted) setState(() => _busy = null);
      _showError(e);
      return;
    }
    if (!mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    await showAppAlertDialog(
      context: context,
      title: context.t('Khôi phục thành công'),
      message: context.t('Dữ liệu đã được khôi phục từ bản sao lưu ngày {date}.',
          {'date': _formatDate(preview.contents.createdAt)}),
      isSuccess: true,
    );
    // Dựng lại app từ đầu để mọi màn hình đọc dữ liệu mới
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AppStartGate()),
      (_) => false,
    );
  }

  /// Nạp lại các cài đặt đang giữ trong bộ nhớ theo dữ liệu vừa khôi phục.
  Future<void> _reloadAppState() async {
    const uid = DatabaseHelper.localUid;
    await AppLanguage.instance.load(uid: uid);
    await AppTheme.instance.load();
    await TransactionService.instance.initActiveLedger(uid);
    await CategoryRepository.instance.loadIconKeys();
    TransactionService.instance.notifyUpdated();
    try {
      await DailyReminderService.instance.scheduleDailyEveningReminder(uid: uid);
    } catch (_) {
      // Không có quyền thông báo thì bỏ qua, không ảnh hưởng dữ liệu
    }
  }

  Future<bool?> _confirmRestore(BackupPreview preview) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text(ctx.t('Khôi phục dữ liệu?'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ctx.t('Bản sao lưu ngày {date}', {'date': _formatDate(preview.contents.createdAt)}),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('• ${ctx.t('{count} giao dịch', {'count': preview.transactionCount})}'),
            Text('• ${ctx.t('{count} sổ sách', {'count': preview.ledgerCount})}'),
            Text('• ${ctx.t('{count} mục tiêu tiết kiệm', {'count': preview.savingsGoalCount})}'),
            const SizedBox(height: 12),
            Text(
              ctx.t('Toàn bộ dữ liệu hiện có trên máy sẽ bị thay bằng bản sao lưu này. Hành động này không thể hoàn tác!'),
              style: TextStyle(fontSize: 13, color: AppColors.expense),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('Hủy'), style: TextStyle(color: AppColors.grey500)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('Khôi phục'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Giao diện
  // ---------------------------------------------------------------------------

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool loading,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: AppColors.tealWhite, shape: BoxShape.circle),
                child: Icon(icon, color: AppColors.tealDark),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: AppColors.grey500)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              loading
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.chevron_right, color: AppColors.grey500),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final idle = _busy == null;
    return PopScope(
      canPop: idle, // không cho đóng giữa chừng khi đang thay database
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.tealWhite,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.grey400, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('Sao lưu & khôi phục'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.darkBeige),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: idle ? () => Navigator.pop(context) : null,
                ),
              ],
            ),
            Text(
              context.t('Dữ liệu chỉ nằm trên máy này. Bản sao lưu gồm mọi sổ sách, giao dịch, danh mục, ngân sách, mục tiêu tiết kiệm và cài đặt.'),
              style: TextStyle(fontSize: 13, color: AppColors.grey500),
            ),
            const SizedBox(height: 16),
            _actionCard(
              icon: Icons.cloud_upload_outlined,
              title: context.t('Tạo bản sao lưu'),
              subtitle: context.t('Xuất toàn bộ dữ liệu ra một file .zip'),
              loading: _busy == 'backup',
              onTap: idle ? _handleBackup : null,
            ),
            const SizedBox(height: 12),
            _actionCard(
              icon: Icons.settings_backup_restore_rounded,
              title: context.t('Khôi phục từ file'),
              subtitle: context.t('Thay dữ liệu hiện tại bằng một bản sao lưu'),
              loading: _busy == 'restore',
              onTap: idle ? _handleRestore : null,
            ),
          ],
        ),
      ),
    );
  }
}
