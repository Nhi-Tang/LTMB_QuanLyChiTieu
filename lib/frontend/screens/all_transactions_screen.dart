import 'package:flutter/material.dart';
import '../../backend/models/transaction_model.dart';
import '../../backend/models/recurring_transaction_model.dart';
import '../../core/utils/money_input_formatter.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/category_icon.dart';
import '../utils/app_translations.dart';
import '../utils/app_language.dart';
import '../utils/transaction_filter.dart';
import '../theme/app_colors.dart';
import '../widgets/transaction_sheet/transaction_detail_sheet.dart';

class AllTransactionsScreen extends StatefulWidget {
  final List<TransactionItem> transactions;

  const AllTransactionsScreen({
    super.key,
    required this.transactions,
  });

  @override
  State<AllTransactionsScreen> createState() => _AllTransactionsScreenState();
}

class _AllTransactionsScreenState extends State<AllTransactionsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _filterType = 'all'; // 'all', 'expense', 'income'
  DatePreset _datePreset = DatePreset.all;
  DayRange? _customRange;
  String? _category;

  /// Bản sao danh sách để cập nhật ngay khi sửa/xoá trong màn này
  late final List<TransactionItem> _transactions = List.of(widget.transactions);

  static const _presetLabels = {
    DatePreset.all: 'Tất cả thời gian',
    DatePreset.thisMonth: 'Tháng này',
    DatePreset.lastMonth: 'Tháng trước',
    DatePreset.last3Months: '3 tháng',
    DatePreset.thisYear: 'Năm nay',
    DatePreset.custom: 'Tùy chọn',
  };

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DayRange? get _range =>
      _datePreset == DatePreset.custom ? _customRange : DayRange.forPreset(_datePreset, DateTime.now());

  TransactionFilter get _filter => TransactionFilter(
        type: _filterType,
        query: _searchQuery,
        range: _range,
        category: _category,
        categoryLabel: context.tCategory,
      );

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _formatDay(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
  static String _formatDateTime(DateTime d) => '${_two(d.hour)}:${_two(d.minute)} - ${_formatDay(d)}';

  String get _dateChipLabel {
    if (_datePreset == DatePreset.custom && _customRange != null) {
      return '${_formatDay(_customRange!.start)} - ${_formatDay(_customRange!.end)}';
    }
    return context.t(_presetLabels[_datePreset]!);
  }

  void _setType(String type) {
    setState(() {
      _filterType = type;
      // Danh mục đang chọn không có ở loại mới (vd. "Lương" khi chuyển sang Chi tiêu) thì bỏ chọn
      if (_category != null && !_filter.availableCategories(_transactions).contains(_category)) {
        _category = null;
      }
    });
  }

  void _clearFilters() {
    setState(() {
      _datePreset = DatePreset.all;
      _customRange = null;
      _category = null;
    });
  }

  void _openTransaction(TransactionItem item) {
    // Bỏ chọn ô tìm kiếm để đóng màn chi tiết xong bàn phím không tự bật lại
    FocusScope.of(context).unfocus();
    showTransactionDetailSheet(
      context,
      item,
      onUpdated: (updated) => setState(() {
        final i = _transactions.indexWhere((t) => t.id == updated.id);
        if (i != -1) _transactions[i] = updated;
      }),
      onDeleted: () => setState(() => _transactions.removeWhere((t) => t.id == item.id)),
    );
  }

  Future<void> _pickDatePreset() async {
    final picked = await showModalBottomSheet<DatePreset>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _sheetHandle(),
            _sheetTitle(ctx.t('Thời gian')),
            for (final preset in DatePreset.values)
              ListTile(
                title: Text(ctx.t(_presetLabels[preset]!) + (preset == DatePreset.custom ? '...' : '')),
                trailing: _datePreset == preset ? Icon(Icons.check_rounded, color: AppColors.ink) : null,
                onTap: () => Navigator.pop(ctx, preset),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;

    if (picked == DatePreset.custom) {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 1, 12, 31),
        initialDateRange: _customRange == null
            ? DateTimeRange(start: DateTime(now.year, now.month, 1), end: now)
            : DateTimeRange(start: _customRange!.start, end: _customRange!.end),
      );
      if (range == null || !mounted) return;
      setState(() {
        _datePreset = DatePreset.custom;
        _customRange = DayRange(range.start, range.end);
      });
    } else {
      setState(() => _datePreset = picked);
    }
  }

  Future<void> _pickCategory() async {
    final categories = _filter.availableCategories(_transactions);
    // Dùng chuỗi rỗng cho "Tất cả danh mục" vì null nghĩa là người dùng đóng sheet
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _sheetHandle(),
              _sheetTitle(ctx.t('Chọn danh mục')),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: Icon(Icons.apps_rounded, color: AppColors.ink),
                      title: Text(ctx.t('Tất cả danh mục')),
                      trailing: _category == null ? Icon(Icons.check_rounded, color: AppColors.ink) : null,
                      onTap: () => Navigator.pop(ctx, ''),
                    ),
                    if (categories.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          ctx.t('Không có giao dịch nào trong khoảng thời gian này.'),
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    for (final name in categories)
                      ListTile(
                        leading: CategoryIcon(
                          categoryOrIconKey: name,
                          size: 32,
                          bgColor: Colors.transparent,
                          iconColor: AppColors.ink,
                        ),
                        title: Text(ctx.tCategory(name)),
                        trailing: _category == name ? Icon(Icons.check_rounded, color: AppColors.ink) : null,
                        onTap: () => Navigator.pop(ctx, name),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _category = picked.isEmpty ? null : picked);
  }

  Widget _sheetHandle() => Container(
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        width: 40,
        height: 4,
        decoration: BoxDecoration(color: AppColors.grey300, borderRadius: BorderRadius.circular(2)),
      );

  Widget _sheetTitle(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      );

  /// Tab lọc dạng chữ gạch chân, giống tab Chi tiêu / Thu nhập ở màn Báo cáo
  Widget _filterTab(String key, String label) {
    final selected = _filterType == key;
    return InkWell(
      onTap: () => _setType(key),
      child: Container(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
        margin: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: selected ? AppColors.ink : Colors.transparent, width: 2),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? AppColors.ink : AppColors.unselectedTab,
          ),
        ),
      ),
    );
  }

  /// Nút lọc dạng viên thuốc: đổi màu khi đang lọc
  Widget _filterChip({required IconData icon, required String label, required bool active, required VoidCallback onTap}) {
    return Material(
      color: active ? AppColors.ink : Colors.transparent,
      shape: StadiumBorder(side: BorderSide(color: active ? AppColors.ink : AppColors.rule)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: active ? Colors.white : AppColors.ink),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: active ? Colors.white : AppColors.ink),
                ),
              ),
              Icon(Icons.arrow_drop_down_rounded, size: 18, color: active ? Colors.white : AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }

  /// "−25.000 đ" / "+1.000 đ"; số 0 không kèm dấu
  static String _signed(double amount, String sign) => '${amount == 0 ? '' : sign}${formatMoney(amount)} đ';

  Widget _totalsBar(FilterTotals totals) {
    final parts = <InlineSpan>[
      TextSpan(text: context.t('{count} giao dịch', {'count': totals.count})),
    ];
    if (_filterType != 'income') {
      parts.addAll([
        const TextSpan(text: '  ·  '),
        TextSpan(text: '${context.t('Chi')} '),
        TextSpan(
          text: _signed(totals.expense, '−'),
          style: TextStyle(color: AppColors.expense, fontWeight: FontWeight.w700),
        ),
      ]);
    }
    if (_filterType != 'expense') {
      parts.addAll([
        const TextSpan(text: '  ·  '),
        TextSpan(text: '${context.t('Thu')} '),
        TextSpan(
          text: _signed(totals.income, '+'),
          style: TextStyle(color: AppColors.income, fontWeight: FontWeight.w700),
        ),
      ]);
    }
    return Text.rich(
      TextSpan(style: TextStyle(fontSize: 13, color: AppColors.textMuted), children: parts),
      maxLines: 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final filter = _filter;
    final transactionsList = filter.apply(_transactions);
    final totals = FilterTotals.of(transactionsList);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppTranslations.tr(lang, 'recent_transactions')),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Ô tìm kiếm kẻ một dòng + tab lọc gạch chân
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              decoration: InputDecoration(
                hintText: context.t('Tìm theo ghi chú, danh mục, số tiền...'),
                prefixIcon: Icon(Icons.search, color: AppColors.textMuted),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() {
                          _searchController.clear();
                          _searchQuery = '';
                        }),
                      )
                    : null,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Container(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.rule))),
              child: Row(
                children: [
                  _filterTab('all', context.t('Tất cả')),
                  _filterTab('expense', context.t('Chi tiêu')),
                  _filterTab('income', context.t('Thu nhập')),
                ],
              ),
            ),
          ),

          // Lọc theo thời gian và danh mục
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _filterChip(
                  icon: Icons.calendar_today_rounded,
                  label: _dateChipLabel,
                  active: _datePreset != DatePreset.all,
                  onTap: _pickDatePreset,
                ),
                _filterChip(
                  icon: Icons.sell_outlined,
                  label: _category == null ? context.t('Tất cả danh mục') : context.tCategory(_category!),
                  active: _category != null,
                  onTap: _pickCategory,
                ),
                if (filter.hasExtraFilters)
                  TextButton(
                    onPressed: _clearFilters,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 34),
                    ),
                    child: Text(context.t('Xoá bộ lọc')),
                  ),
              ],
            ),
          ),

          // Số giao dịch và tổng tiền của kết quả lọc
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: _totalsBar(totals),
          ),

          // Danh sách dạng dòng kẻ
          Expanded(
            child: transactionsList.isEmpty
                ? Center(
                    child: Text(
                      // Đang lọc / tìm kiếm thì nói rõ là không có kết quả khớp
                      filter.hasExtraFilters || _searchQuery.isNotEmpty || _filterType != 'all'
                          ? context.t('Không có giao dịch phù hợp với bộ lọc.')
                          : context.t('Chưa có giao dịch nào.'),
                      style: TextStyle(color: AppColors.textMuted, fontSize: 15),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: transactionsList.length,
                    separatorBuilder: (context, index) => Divider(height: 1, color: AppColors.rule),
                    itemBuilder: (context, index) {
                      final item = transactionsList[index];
                      return InkWell(
                        onTap: () => _openTransaction(item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              CategoryIcon(
                                categoryOrIconKey: item.category,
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
                                      context.tTitle(item),
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        // Giao dịch do khoản định kỳ tự ghi vào sổ
                                        if (RecurringTransaction.isGeneratedId(item.id)) ...[
                                          Icon(Icons.repeat_rounded, size: 13, color: AppColors.textMuted),
                                          const SizedBox(width: 3),
                                        ],
                                        Expanded(
                                          child: Text(
                                            '${AppTranslations.trCategory(lang, item.category)} · ${_formatDateTime(item.date)}',
                                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              MoneyText(
                                amount: item.amount,
                                prefix: item.isExpense ? '−' : '+',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: item.isExpense ? AppColors.expense : AppColors.income,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
