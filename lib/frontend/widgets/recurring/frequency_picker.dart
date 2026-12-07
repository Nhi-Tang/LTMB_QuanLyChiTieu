import 'package:flutter/material.dart';
import '../../../backend/models/recurring_transaction_model.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_language.dart';

/// Tên chu kỳ theo ngôn ngữ hiện tại; null là "Không lặp lại".
String frequencyLabel(BuildContext context, RecurringFrequency? frequency) {
  switch (frequency) {
    case null:
      return context.t('Không lặp lại');
    case RecurringFrequency.daily:
      return context.t('Hằng ngày');
    case RecurringFrequency.weekly:
      return context.t('Hằng tuần');
    case RecurringFrequency.monthly:
      return context.t('Hằng tháng');
    case RecurringFrequency.yearly:
      return context.t('Hằng năm');
  }
}

/// Chọn chu kỳ lặp. Trả về null khi người dùng đóng sheet; `(value: null)` là "Không lặp lại".
Future<({RecurringFrequency? value})?> showFrequencyPicker(
  BuildContext context, {
  required RecurringFrequency? selected,
  bool allowNone = true,
}) {
  final options = <RecurringFrequency?>[
    if (allowNone) null,
    ...RecurringFrequency.values,
  ];
  return showModalBottomSheet<({RecurringFrequency? value})>(
    context: context,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: AppColors.rule, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              ctx.t('Lặp lại'),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink),
            ),
          ),
          for (final f in options)
            ListTile(
              leading: Icon(f == null ? Icons.block_rounded : Icons.repeat_rounded, color: AppColors.ink),
              title: Text(frequencyLabel(ctx, f)),
              trailing: f == selected ? Icon(Icons.check_rounded, color: AppColors.ink) : null,
              onTap: () => Navigator.pop(ctx, (value: f)),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
