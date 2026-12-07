import 'package:flutter/material.dart';
import '../../backend/models/transaction_model.dart';
import '../../backend/models/user_model.dart';
import '../../backend/services/bank_notification_listener_manager.dart';
import '../../backend/services/avatar_service.dart';
import '../../backend/services/recurring_service.dart';
import '../../backend/services/daily_reminder_service.dart';
import '../../backend/services/transaction_service.dart';
import '../../backend/services/totals_calculator.dart';
import '../../core/widgets/notebook_tab_bar.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../widgets/app_alert_dialog.dart';
import '../widgets/notification/notification_permission_prompt.dart';
import '../widgets/transaction_sheet/new_transaction_sheet.dart';
import 'home_tab.dart';
import 'profile_tab.dart';
import 'receipt_camera_screen.dart';
import 'reports_tab.dart';
import 'savings_tab.dart';
import '../utils/app_language.dart';

class HomeScreen extends StatefulWidget {
  final UserModel currentUser;

  const HomeScreen({super.key, required this.currentUser});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _currentTabIndex = 0;
  late DateTime _selectedMonth;
  late UserModel _currentUser;
  String _selectedAvatarKey = 'mousey';
  String get _lang => AppLanguage.instance.value;

  // Transactions list
  final List<TransactionItem> _transactions = [];
  final TransactionService _transactionService = TransactionService();

  @override
  void initState() {
    super.initState();
    _currentUser = widget.currentUser;
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _loadPreferences();
    _loadTransactions();
    _transactionService.addListener(_loadTransactions);
    WidgetsBinding.instance.addObserver(this);
    BankNotificationListenerManager.instance.startListening(uid: _currentUser.uid);
    // Lần đầu vào app: hỏi quyền thông báo
    WidgetsBinding.instance.addPostFrameCallback((_) => _askNotificationPermission());
  }

  void _askNotificationPermission() {
    final uid = _currentUser.uid;
    if (!mounted || uid == null) return;
    NotificationPermissionPrompt.maybeAsk(context, uid: uid);
  }

  Future<void> _loadPreferences() async {
    await AppLanguage.instance.load(uid: _currentUser.uid);
    final avatarKey = await AvatarService.load();
    if (mounted) setState(() => _selectedAvatarKey = avatarKey);
  }

  @override
  void dispose() {
    _transactionService.removeListener(_loadTransactions);
    WidgetsBinding.instance.removeObserver(this);
    BankNotificationListenerManager.instance.stopListening();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Rời app: đặt lại lịch nhắc tối để nội dung có số giao dịch chờ xác nhận mới nhất
    if (state == AppLifecycleState.paused) {
      DailyReminderService.instance.scheduleDailyEveningReminder(uid: _currentUser.uid);
    }
    // Quay lại app (có thể đã qua ngày mới): ghi các khoản định kỳ vừa đến hạn
    if (state == AppLifecycleState.resumed) {
      RecurringService.instance.generateDue();
    }
  }

  Future<void> _loadTransactions() async {
    final txs = await _transactionService.getTransactions();
    if (!mounted) return;
    setState(() {
      _transactions.clear();
      _transactions.addAll(txs);
    });
  }

  List<TransactionItem> get _filteredTransactions {
    return _transactions.where((t) =>
      !t.isDeleted &&
      t.date.year == _selectedMonth.year &&
      t.date.month == _selectedMonth.month
    ).toList();
  }

  // Calculate totals using TotalsCalculator
  double get _totalIncome => TotalsCalculator.calculateTotalIncome(_filteredTransactions);
  double get _totalExpense => TotalsCalculator.calculateTotalExpense(_filteredTransactions);
  double get _totalBalance => TotalsCalculator.calculateBalance(_transactions);

  void _showAddTransactionModal({bool defaultExpense = true, TransactionItem? editingTransaction}) {
    NewTransactionSheet.show(
      context: context,
      defaultExpense: defaultExpense,
      editingTransaction: editingTransaction,
      onSave: (newItem) async {
        await _transactionService.addTransaction(newItem);
        _loadTransactions();
      },
    );
  }

  Future<void> _openReceiptCamera() async {
    final saved = await ReceiptCameraScreen.open(
      context,
      onSave: (newItem) async {
        await _transactionService.addTransaction(newItem);
        _loadTransactions();
      },
    );
    if (!saved || !mounted) return;
    showSuccessSnackBar(ScaffoldMessenger.of(context), context.t('Đã lưu giao dịch mới thành công!'));
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang;

    final navItems = [
      NotebookTabItemData(
        keyName: 'home',
        label: AppTranslations.tr(lang, 'home'),
        assetPath: 'assets/icon/tab_trang_chu.png',
      ),
      NotebookTabItemData(
        keyName: 'savings',
        label: AppTranslations.tr(lang, 'savings'),
        assetPath: 'assets/icon/tab_tiet_kiem.png',
      ),
      NotebookTabItemData(
        keyName: 'reports',
        label: AppTranslations.tr(lang, 'reports'),
        assetPath: 'assets/icon/tab_bao_cao.png',
      ),
      NotebookTabItemData(
        keyName: 'profile',
        label: AppTranslations.tr(lang, 'profile'),
        assetPath: 'assets/icon/tab_ca_nhan.png',
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        // Giữ trạng thái từng tab bằng IndexedStack (4 tab)
        child: IndexedStack(
          index: _currentTabIndex,
          children: [
            HomeTab(
              currentUser: _currentUser,
              selectedAvatarKey: _selectedAvatarKey,
              selectedMonth: _selectedMonth,
              totalIncome: _totalIncome,
              totalExpense: _totalExpense,
              totalBalance: _totalBalance,
              transactions: _transactions,
              onAddIncome: () => _showAddTransactionModal(defaultExpense: false),
              onAddExpense: () => _showAddTransactionModal(defaultExpense: true),
            ),
            SavingsTab(
              selectedAvatarKey: _selectedAvatarKey,
              userName: context.tUserName(_currentUser.name),
            ),
            ReportsTab(
              transactions: _transactions,
            ),
            ProfileTab(
              currentUser: _currentUser,
              selectedAvatarKey: _selectedAvatarKey,
              onUserUpdated: (updatedUser) {
                setState(() {
                  _currentUser = updatedUser;
                });
              },
              onAvatarChanged: (newAvatarKey) {
                // Hộp thoại hồ sơ đã lưu ảnh qua AvatarService, ở đây chỉ cập nhật giao diện
                setState(() {
                  _selectedAvatarKey = newAvatarKey;
                  _currentUser = _currentUser.copyWith(photoUrl: newAvatarKey);
                });
              },
              onLanguageChanged: (newLanguage) {
                AppLanguage.instance.change(newLanguage, uid: _currentUser.uid);
              },
            ),
          ],
        ),
      ),
      // Nút (+) ghi giao dịch chỉ hiện ở Trang chủ, như cây bút kẹp vào sổ
      floatingActionButton: _currentTabIndex == 0
          ? FloatingActionButton(
              heroTag: 'home_add_tx_fab',
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              onPressed: () => _showAddTransactionModal(defaultExpense: true),
              child: const Icon(Icons.edit_rounded, size: 24),
            )
          : null,
      bottomNavigationBar: NotebookTabBar(
        items: navItems,
        currentIndex: _currentTabIndex,
        onCenterTap: _openReceiptCamera,
        centerLabel: context.t('Quét hoá đơn'),
        onChanged: (index) {
          setState(() {
            _currentTabIndex = index;
          });
        },
      ),
    );
  }
}
