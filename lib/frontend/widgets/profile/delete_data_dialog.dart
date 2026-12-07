import 'package:flutter/material.dart';
import '../../../backend/database/db_helper.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_language.dart';
import '../../utils/app_reload.dart';
import '../app_alert_dialog.dart';
import 'backup_restore_sheet.dart';

/// Xoá toàn bộ dữ liệu tài chính, đưa app về như lúc mới cài (giữ hồ sơ và cài đặt).
void showDeleteMyDataDialog(BuildContext context) {
  bool isDeleting = false;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        Widget bullet(String text) => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• $text', style: TextStyle(fontSize: 14, color: AppColors.black87)),
            );

        Future<void> deleteAll() async {
          setDialogState(() => isDeleting = true);
          try {
            await DatabaseHelper.instance.wipeAllData();
            await reloadAppState();
          } catch (e) {
            if (ctx.mounted) Navigator.pop(ctx);
            if (!context.mounted) return;
            showAppAlertDialog(
              context: context,
              title: context.t('Lỗi'),
              message: context.t('Đã có lỗi xảy ra: {e}', {'e': e}),
              isSuccess: false,
            );
            return;
          }
          if (!ctx.mounted) return;
          final navigator = Navigator.of(ctx, rootNavigator: true);
          Navigator.pop(ctx);
          if (!context.mounted) return;
          await showAppAlertDialog(
            context: context,
            title: context.t('Đã xóa dữ liệu'),
            message: context.t('Toàn bộ dữ liệu đã được xoá. App đã trở về như lúc mới cài.'),
            isSuccess: true,
          );
          // Dựng lại app để mọi màn hình (tiết kiệm, ngân sách, báo cáo...) đọc dữ liệu mới
          restartApp(navigator);
        }

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.t('Cảnh báo xóa dữ liệu'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.t('Những dữ liệu sau sẽ bị xoá vĩnh viễn:'),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                bullet(context.t('Mọi giao dịch và giao dịch chờ xác nhận')),
                bullet(context.t('Sổ sách tự tạo')),
                bullet(context.t('Ngân sách và mục tiêu tiết kiệm')),
                bullet(context.t('Danh mục tự tạo (danh mục mặc định được đặt lại)')),
                bullet(context.t('Thông báo trong app')),
                const SizedBox(height: 10),
                Text(
                  context.t('Hồ sơ (tên, ảnh đại diện) và cài đặt được giữ nguyên.'),
                  style: TextStyle(fontSize: 13, color: AppColors.grey500),
                ),
                const SizedBox(height: 10),
                Text(
                  context.t('Hành động này không thể hoàn tác!'),
                  style: TextStyle(fontSize: 13, color: AppColors.expense, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                // Gợi ý sao lưu trước khi xoá
                TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: isDeleting
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          BackupRestoreSheet.show(context);
                        },
                  icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: Text(context.t('Sao lưu trước khi xoá')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(ctx),
              child: Text(context.t('Hủy'), style: TextStyle(color: AppColors.grey500)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: isDeleting ? null : deleteAll,
              child: isDeleting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(context.t('Xác nhận Xóa'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    ),
  );
}
