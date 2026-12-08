import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../models/wallet_model.dart';
import '../providers/goal_provider.dart';
import '../providers/lend_borrow_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/sms_draft_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/sms_parser.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// Add or edit an account: the balance large at the top, then flat rows for
/// name, type and (for bank accounts and cards) the bank and last digits,
/// which link the account to that bank's SMS.
class AddEditWalletScreen extends StatefulWidget {
  final WalletModel? wallet; // null = add mode, non-null = edit mode
  const AddEditWalletScreen({super.key, this.wallet});

  @override
  State<AddEditWalletScreen> createState() => _AddEditWalletScreenState();
}

class _AddEditWalletScreenState extends State<AddEditWalletScreen> {
  final _nameController = TextEditingController();
  final _balanceController = TextEditingController();
  final _digitsController = TextEditingController();
  final _noteController = TextEditingController();
  final _balanceFocus = FocusNode();

  WalletType _type = WalletType.cash;
  Color _color = WalletType.cash.defaultColor;
  IconData _icon = WalletType.cash.defaultIcon;
  bool _includeInTotal = true;
  WalletStatus _status = WalletStatus.available;
  String? _bank;
  bool _iconChosen = false;
  bool _isSaving = false;

  bool get _isEditMode => widget.wallet != null;

  /// Types that belong to a bank, so a bank and account digits make sense.
  bool get _hasBank =>
      _type == WalletType.bankAccount ||
      _type == WalletType.card ||
      _type == WalletType.savings;

  bool get _canSave => _nameController.text.trim().isNotEmpty && !_isSaving;

  @override
  void initState() {
    super.initState();
    final w = widget.wallet;
    if (w != null) {
      _nameController.text = w.name;
      _balanceController.text = _formatInput(w.balance);
      _noteController.text = w.note ?? '';
      _digitsController.text = w.accountLast4 ?? '';
      _type = w.type;
      _color = w.color;
      _icon = w.icon;
      _iconChosen = true;
      _includeInTotal = w.includeInTotal;
      _status = w.status;
      _bank = w.bank;
    } else {
      // Like a calculator: start at 0 and type the balance straight away.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _balanceFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    _digitsController.dispose();
    _noteController.dispose();
    _balanceFocus.dispose();
    super.dispose();
  }

  static String _formatInput(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _setType(WalletType type) {
    setState(() {
      _type = type;
      if (!_iconChosen) {
        _icon = type.defaultIcon;
        _color = type.defaultColor;
      }
      switch (type) {
        case WalletType.savings:
          _status = WalletStatus.saved;
          _includeInTotal = true;
        case WalletType.kokoMintpay:
          _status = WalletStatus.installment;
          _includeInTotal = false;
        default:
          _status = WalletStatus.available;
          _includeInTotal = true;
      }
      if (!_hasBank) {
        _bank = null;
        _digitsController.clear();
      }
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final provider = context.read<WalletProvider>();

    final taken = provider.wallets.any((w) =>
        w.id != widget.wallet?.id &&
        w.name.toLowerCase() == name.toLowerCase());
    if (taken) {
      _showMessage('You already have an account called "$name".');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final digits = _digitsController.text.trim();
      final balance = double.tryParse(_balanceController.text.trim()) ?? 0;
      final old = widget.wallet;
      // A balance typed by hand is the newest one; older SMS balances
      // mustn't overwrite it.
      final typedNew = old == null ||
          balance != old.balance ||
          _bank != old.bank ||
          digits != (old.accountLast4 ?? '');
      final wallet = WalletModel(
        id: widget.wallet?.id,
        name: name,
        type: _type,
        balance: balance,
        iconCodePoint: _icon.codePoint,
        colorValue: _color.toARGB32(),
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        includeInTotal: _includeInTotal,
        status: _status,
        createdAt: widget.wallet?.createdAt ?? DateTime.now(),
        // These link the account to its bank SMS.
        bank: _hasBank ? _bank : null,
        accountLast4: _hasBank && digits.isNotEmpty ? digits : null,
        balanceUpdatedAt: typedNew ? DateTime.now() : old.balanceUpdatedAt,
      );

      if (old != null) {
        await provider.updateWallet(wallet);
        // Entries filed under the old name now carry the new one.
        if (old.name != name && mounted) await _reloadNames();
      } else {
        await provider.addWallet(wallet);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _showMessage('Could not save the account: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _reloadNames() async {
    final transactions = context.read<TransactionProvider>();
    final loans = context.read<LendBorrowProvider>();
    final goals = context.read<GoalProvider>();
    final drafts = context.read<SmsDraftProvider>();
    await transactions.loadAll();
    await loans.loadEntries();
    await goals.loadGoals();
    await drafts.refresh();
  }

  Future<void> _delete() async {
    final wallet = widget.wallet!;
    final provider = context.read<WalletProvider>();
    if (provider.wallets.length <= 1) {
      _showMessage('Keep at least one account. Add another one first.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${wallet.name}?',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(
          'Its transactions stay in your history. Transfers to and from it '
          "are removed, and other accounts keep their balances. You can't "
          'undo this.',
          style: GoogleFonts.inter(fontSize: 15, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete',
                style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    color: AppUi.errorText(context))),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await provider.deleteWallet(wallet.id!);
      navigator.pop(true);
    } catch (e) {
      _showMessage('Could not delete the account: $e');
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final divider =
        Divider(height: 1, thickness: 1, color: AppUi.border(context));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IconButton(
            style: AppUi.roundIconStyle(context),
            icon: const Icon(Icons.chevron_left_rounded, size: 22),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: Text(
          _isEditMode ? 'Edit Account' : 'New Account',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
        actions: [
          if (_isEditMode)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: 'Delete account',
                style: AppUi.roundIconStyle(context),
                icon: Icon(Icons.delete_outline_rounded,
                    size: 20, color: AppUi.errorText(context)),
                onPressed: _delete,
              ),
            ),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _BalanceHero(
            symbol: symbol,
            controller: _balanceController,
            focusNode: _balanceFocus,
            allowNegative:
                _type == WalletType.card || _type == WalletType.kokoMintpay,
            caption: _isEditMode ? 'Current balance' : 'Starting balance',
          ),
          divider,
          _NameRow(
            controller: _nameController,
            icon: _icon,
            color: _color,
            onChanged: () => setState(() {}),
            onIconTap: _pickLook,
          ),
          divider,
          FormPickerRow(
            leading: Icons.category_rounded,
            label: 'Account type',
            value: _type.displayName,
            onTap: _pickType,
          ),
          divider,
          if (_hasBank) ...[
            FormPickerRow(
              leading: Icons.account_balance_rounded,
              label: 'Bank',
              value: _bank ?? 'Choose bank',
              muted: _bank == null,
              onTap: _pickBank,
            ),
            divider,
            _DigitsRow(
              controller: _digitsController,
              onChanged: () => setState(() {}),
            ),
            divider,
            FormHintText(
              _bank == null
                  ? 'Pick the bank to fill this account from its SMS alerts.'
                  : 'Transactions from $_bank SMS'
                      '${_digitsController.text.trim().isEmpty ? '' : ' for this account'}'
                      ' will be added here automatically.',
            ),
          ],
          _SwitchRow(
            label: 'Include in total balance',
            value: _includeInTotal,
            onChanged: (v) => setState(() => _includeInTotal = v),
          ),
          divider,
          _NoteRow(controller: _noteController),
          divider,
          const SizedBox(height: 24),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: _canSave ? _save : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppUi.raised(context),
              disabledForegroundColor: AppUi.textHint(context),
              shape: const StadiumBorder(),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : Text(
                    _isEditMode ? 'Save Changes' : 'Create Account',
                    style: GoogleFonts.inter(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ),
    );
  }

  // ── Pickers ────────────────────────────────────────────────────────────────

  Future<void> _pickType() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<WalletType>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => FormSheet(
        title: 'Account type',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in WalletType.values)
              FormSheetOption(
                icon: t.defaultIcon,
                color: t.defaultColor,
                title: t.displayName,
                subtitle: _typeHint(t),
                selected: t == _type,
                onTap: () => Navigator.pop(context, t),
              ),
          ],
        ),
      ),
    );
    if (picked != null && picked != _type) _setType(picked);
  }

  static String _typeHint(WalletType t) {
    switch (t) {
      case WalletType.cash:
        return 'Money in your wallet or at home';
      case WalletType.bankAccount:
        return 'Current or savings account at a bank';
      case WalletType.card:
        return 'Credit or debit card';
      case WalletType.savings:
        return 'Money set aside, like a fixed deposit';
      case WalletType.business:
        return 'Money you keep for a business';
      case WalletType.kokoMintpay:
        return 'Buy now, pay later instalments';
    }
  }

  Future<void> _pickBank() async {
    FocusScope.of(context).unfocus();
    final banks = SmsParser.bankNames;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => FormSheet(
        title: 'Bank',
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final b in banks)
                FormSheetOption(
                  icon: Icons.account_balance_rounded,
                  color: _color,
                  title: _bankLabel(b),
                  selected: b == _bank,
                  onTap: () => Navigator.pop(context, b),
                ),
              FormSheetOption(
                icon: Icons.block_rounded,
                color: AppUi.textSecondary(context),
                title: 'No bank',
                subtitle: "Don't fill this account from SMS",
                selected: _bank == null,
                onTap: () => Navigator.pop(context, ''),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _bank = picked.isEmpty ? null : picked);
  }

  /// Friendlier names for banks whose SMS name is in capitals.
  static String _bankLabel(String bank) {
    if (bank.length > 4 && bank == bank.toUpperCase()) {
      return bank[0] + bank.substring(1).toLowerCase();
    }
    return bank;
  }

  Future<void> _pickLook() async {
    FocusScope.of(context).unfocus();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheet) {
          void update(VoidCallback fn) {
            setState(fn);
            setSheet(() {});
          }

          return FormSheet(
            title: 'Icon and colour',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final ic in _icons)
                        _RoundChoice(
                          selected: ic.codePoint == _icon.codePoint,
                          color: _color,
                          onTap: () => update(() {
                            _icon = ic;
                            _iconChosen = true;
                          }),
                          child: Icon(ic,
                              size: 24,
                              color: ic.codePoint == _icon.codePoint
                                  ? _color
                                  : AppUi.textSecondary(context)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final wc in WalletColors.all)
                        GestureDetector(
                          onTap: () => update(() {
                            _color = wc.color;
                            _iconChosen = true;
                          }),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: wc.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: wc.color.toARGB32() == _color.toARGB32()
                                    ? AppUi.textPrimary(context)
                                    : Colors.transparent,
                                width: 3,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static const List<IconData> _icons = [
    Icons.account_balance_wallet_rounded,
    Icons.account_balance_rounded,
    Icons.credit_card_rounded,
    Icons.savings_rounded,
    Icons.payments_rounded,
    Icons.currency_rupee_rounded,
    Icons.business_center_rounded,
    Icons.shopping_bag_rounded,
    Icons.phone_android_rounded,
    Icons.trending_up_rounded,
  ];
}

// ── Rows ──────────────────────────────────────────────────────────────────────

class _BalanceHero extends StatelessWidget {
  final String symbol;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool allowNegative;
  final String caption;

  const _BalanceHero({
    required this.symbol,
    required this.controller,
    required this.focusNode,
    required this.allowNegative,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final big = GoogleFonts.inter(
      fontSize: 56,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.5,
      color: AppUi.textPrimary(context),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 36),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(symbol,
                    style: big.copyWith(color: AppUi.textHint(context))),
                const SizedBox(width: 10),
                Flexible(
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      style: big,
                      textAlign: TextAlign.start,
                      keyboardType: TextInputType.numberWithOptions(
                          decimal: true, signed: allowNegative),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(allowNegative
                            ? r'^-?\d*\.?\d{0,2}'
                            : r'^\d*\.?\d{0,2}')),
                        LengthLimitingTextInputFormatter(12),
                      ],
                      decoration: bareInput(
                        hintText: '0',
                        hintStyle: big.copyWith(color: AppUi.textHint(context)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              caption,
              style: GoogleFonts.inter(
                  fontSize: 14, color: AppUi.textSecondary(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  final TextEditingController controller;
  final IconData icon;
  final Color color;
  final VoidCallback onChanged;
  final VoidCallback onIconTap;

  const _NameRow({
    required this.controller,
    required this.icon,
    required this.color,
    required this.onChanged,
    required this.onIconTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Tooltip(
            message: 'Change icon',
            child: InkWell(
              onTap: onIconTap,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 26),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: (_) => onChanged(),
              textCapitalization: TextCapitalization.words,
              style: GoogleFonts.inter(
                  fontSize: 18, color: AppUi.textPrimary(context)),
              decoration: bareInput(
                hintText: 'Account name',
                hintStyle: GoogleFonts.inter(
                    fontSize: 18, color: AppUi.textHint(context)),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              icon: Icon(Icons.close_rounded,
                  color: AppUi.textSecondary(context)),
              onPressed: () {
                controller.clear();
                onChanged();
              },
            ),
        ],
      ),
    );
  }
}

class _DigitsRow extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onChanged;
  const _DigitsRow({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          const FormRowIcon(Icons.pin_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Account or card ends with',
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
                const SizedBox(height: 2),
                TextField(
                  controller: controller,
                  onChanged: (_) => onChanged(),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  style: GoogleFonts.inter(
                      fontSize: 18,
                      letterSpacing: 2,
                      color: AppUi.textPrimary(context)),
                  decoration: bareInput(
                    hintText: 'Last digits (optional)',
                    hintStyle: GoogleFonts.inter(
                        fontSize: 18,
                        letterSpacing: 0,
                        color: AppUi.textHint(context)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
      child: Row(
        children: [
          const FormRowIcon(Icons.functions_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: Text(label,
                style: GoogleFonts.inter(
                    fontSize: 16, color: AppUi.textPrimary(context))),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  final TextEditingController controller;
  const _NoteRow({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          const FormRowIcon(Icons.notes_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: 100,
              maxLines: null,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context)),
              decoration: bareInput(
                counterText: '',
                hintText: 'Note (optional)',
                hintStyle: GoogleFonts.inter(
                    fontSize: 16, color: AppUi.textHint(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sheets ────────────────────────────────────────────────────────────────────

class _RoundChoice extends StatelessWidget {
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  const _RoundChoice({
    required this.selected,
    required this.color,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color:
              selected ? color.withValues(alpha: 0.16) : AppUi.raised(context),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 2,
          ),
        ),
        child: child,
      ),
    );
  }
}
