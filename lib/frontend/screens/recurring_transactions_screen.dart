import 'package:flutter/material.dart';
import '../../backend/models/recurring_transaction_model.dart';
import '../../backend/services/recurring_service.dart';
import '../../core/utils/money_input_formatter.dart';
import '../../core/widgets/category_icon.dart';
import '../../core/widgets/money_text.dart';
import '../theme/app_colors.dart';
import '../utils/app_language.dart';
import '../widgets/recurring/frequency_picker.dart';

/// Danh sách giao dịch định kỳ của một sổ: xem lần tới, sửa, tạm dừng, xoá.
class RecurringTransactionsScreen extends StatefulWidget {
  final String ledgerId;

  const RecurringTransactionsScreen({super.key, required this.ledgerId});

  @override
  State<RecurringTransactionsScreen> createState() => _RecurringTransactionsScreenState();
}

class _RecurringTransactionsScreenState extends State<RecurringTransactionsScreen> {
  List<RecurringTransaction>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await RecurringService.instance.list(ledgerId: widget.ledgerId);
    if (mounted) setState(() => _items = items);
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _formatDay(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

  String _name(RecurringTransaction r) => r.note.isNotEmpty ? r.note : context.tCategory(r.category);

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Giao dịch định kỳ'))),
      body: items == null
          ? Center(child: CircularProgressIndicator(color: AppColors.ink))
          : items.isEmpty
              ? _buildEmpty()
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.rule),
                  itemBuilder: (context, index) => _buildRow(items[index]),
                ),
    );
  }

  Widget _buildEmpty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.repeat_rounded, size: 48, color: AppColors.textMuted),
              const SizedBox(height: 12),
              Text(
                context.t('Chưa có giao dịch định kỳ nào.'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.ink),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                context.t('Khi ghi giao dịch, chọn "Lặp lại" để app tự ghi vào sổ theo chu kỳ.'),
                style: TextStyle(fontSize: 14, color: AppColors.textMuted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );

  Widget _buildRow(RecurringTransaction r) {
    final muted = !r.isActive;
    final status = r.isActive
        ? context.t('Lần tới: {date}', {'date': _formatDay(r.nextDate)})
        : context.t('Đã tạm dừng');
    return InkWell(
      onTap: () => _openEditor(r),
      child: Opacity(
        opacity: muted ? 0.55 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              CategoryIcon(
                categoryOrIconKey: r.category,
                size: 40,
                bgColor: Colors.transparent,
                iconColor: AppColors.ink,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name(r),
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${frequencyLabel(context, r.frequency)} · $status',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MoneyText(
                amount: r.amount,
                prefix: r.isExpense ? '−' : '+',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: r.isExpense ? AppColors.expense : AppColors.income,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openEditor(RecurringTransaction r) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _RecurringEditor(rule: r),
    );
    if (changed == true) await _load();
  }
}

class _RecurringEditor extends StatefulWidget {
  final RecurringTransaction rule;

  const _RecurringEditor({required this.rule});

  @override
  State<_RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends State<_RecurringEditor> {
  late final TextEditingController _amount =
      TextEditingController(text: formatMoney(widget.rule.amount));
  late final TextEditingController _note = TextEditingController(text: widget.rule.note);
  late RecurringFrequency _frequency = widget.rule.frequency;
  late bool _active = widget.rule.isActive;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickFrequency() async {
    final picked = await showFrequencyPicker(context, selected: _frequency, allowNone: false);
    final value = picked?.value;
    if (value != null && mounted) setState(() => _frequency = value);
  }

  Future<void> _save() async {
    final amount = parseMoney(_amount.text).toDouble();
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.t('Vui lòng nhập số tiền hợp lệ!')), backgroundColor: Colors.orange),
      );
      return;
    }
    setState(() => _busy = true);
    final rule = widget.rule;
    final note = _note.text.trim();
    final service = RecurringService.instance;
    await service.update(rule, amount: amount, title: note.isEmpty ? rule.category : note, frequency: _frequency);
    if (_active != rule.isActive) {
      final saved = (await service.list(ledgerId: rule.ledgerId)).firstWhere((r) => r.id == rule.id);
      await service.setActive(saved, _active);
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(ctx.t('Xoá giao dịch định kỳ?'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        content: Text(ctx.t('Các giao dịch đã ghi vào sổ trước đó vẫn được giữ lại.')),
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
            child: Text(ctx.t('Xóa')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    await RecurringService.instance.delete(widget.rule);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final rule = widget.rule;
    final amountColor = rule.isExpense ? AppColors.expense : AppColors.income;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.rule, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CategoryIcon(categoryOrIconKey: rule.category, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tCategory(rule.category),
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
                            overflow: TextOverflow.ellipsis),
                        Text(context.t('Sửa giao dịch định kỳ'),
                            style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [MoneyInputFormatter()],
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: amountColor),
                decoration: InputDecoration(
                  labelText: context.t('Số tiền (đ)'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                decoration: InputDecoration(
                  labelText: context.t('Ghi chú'),
                  hintText: context.t('Thêm ghi chú...'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.repeat_rounded, color: AppColors.ink),
                title: Text(context.t('Lặp lại')),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(frequencyLabel(context, _frequency),
                        style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
                    Icon(Icons.chevron_right, color: AppColors.textMuted),
                  ],
                ),
                onTap: _busy ? null : _pickFrequency,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.t('Tự ghi vào sổ')),
                subtitle: Text(
                  _active ? context.t('Đang chạy') : context.t('Đã tạm dừng'),
                  style: TextStyle(color: AppColors.textMuted),
                ),
                value: _active,
                onChanged: _busy ? null : (v) => setState(() => _active = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _busy ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(context.t('Xóa')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.ink,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _busy ? null : _save,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(context.t('Lưu thay đổi')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
