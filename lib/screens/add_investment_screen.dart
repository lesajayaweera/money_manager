import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../models/investment_model.dart';
import '../providers/investment_provider.dart';
import '../providers/settings_provider.dart';
import '../services/cse_service.dart';
import '../widgets/company_logo.dart';
import '../widgets/company_overview.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// Add a holding, or edit one. The fields shown depend on the kind: a stock
/// is picked from the exchange list, a deposit has a rate and a term, gold is
/// by weight and a unit trust is by units.
class AddInvestmentScreen extends StatefulWidget {
  final InvestmentType type;
  final Investment? existing;

  const AddInvestmentScreen({super.key, required this.type, this.existing});

  @override
  State<AddInvestmentScreen> createState() => _AddInvestmentScreenState();
}

class _AddInvestmentScreenState extends State<AddInvestmentScreen> {
  final _name = TextEditingController();
  final _quantity = TextEditingController();
  final _buyPrice = TextEditingController();
  final _currentPrice = TextEditingController();
  final _rate = TextEditingController();
  final _note = TextEditingController();

  String? _symbol;

  /// The listing picked from the exchange, with its price and logo.
  CseQuote? _quote;
  DateTime _start = DateTime.now();
  DateTime? _maturity;
  bool _saving = false;

  InvestmentType get _type => widget.type;
  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = e.name;
      _symbol = e.symbol;
      _quantity.text = _plain(e.quantity);
      _buyPrice.text = _plain(e.buyPrice);
      if (e.currentPrice != null && _type.manualPrice) {
        _currentPrice.text = _plain(e.currentPrice!);
      } else if (e.currentPrice != null && e.symbol == null) {
        _currentPrice.text = _plain(e.currentPrice!);
      }
      if (e.interestRate != null) _rate.text = _plain(e.interestRate!);
      _start = e.startDate;
      _maturity = e.maturityDate;
      _note.text = e.note ?? '';
    } else if (_type == InvestmentType.gold) {
      _name.text = 'Gold';
    }
    if (_type == InvestmentType.fixedDeposit) _quantity.text = '1';
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _buyPrice.dispose();
    _currentPrice.dispose();
    _rate.dispose();
    _note.dispose();
    super.dispose();
  }

  static String _plain(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

  double? _num(TextEditingController c) {
    final v = double.tryParse(c.text.trim());
    return v == null || v <= 0 ? null : v;
  }

  /// Everything needed to save is filled in and makes sense.
  bool get _valid {
    if (_name.text.trim().isEmpty) return false;
    if (_type == InvestmentType.stock && _symbol == null) return false;
    if (_num(_buyPrice) == null) return false;
    if (_type != InvestmentType.fixedDeposit && _num(_quantity) == null) {
      return false;
    }
    if (_type == InvestmentType.fixedDeposit) {
      final m = _maturity;
      if (m != null && !m.isAfter(_start)) return false;
    }
    return true;
  }

  String? get _maturityProblem {
    final m = _maturity;
    if (_type == InvestmentType.fixedDeposit &&
        m != null &&
        !m.isAfter(_start)) {
      return 'The maturity date has to be after the start date';
    }
    return null;
  }

  Future<void> _pickStock() async {
    FocusScope.of(context).unfocus();
    final provider = context.read<InvestmentProvider>();
    final picked = await showModalBottomSheet<CseQuote>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: provider,
        child: _StockPickerSheet(selected: _symbol),
      ),
    );
    if (picked == null) return;
    setState(() {
      _quote = picked;
      _symbol = picked.symbol;
      _name.text = picked.name;
      if (_buyPrice.text.trim().isEmpty) _buyPrice.text = _plain(picked.price);
    });
  }

  Future<void> _pickDate({required bool maturity}) async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final initial = maturity
        ? (_maturity ?? _start.add(const Duration(days: 365)))
        : _start;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: maturity ? _start.add(const Duration(days: 1)) : DateTime(2000),
      lastDate: maturity ? DateTime(now.year + 50) : now,
    );
    if (picked == null) return;
    setState(() {
      if (maturity) {
        _maturity = picked;
      } else {
        _start = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<InvestmentProvider>();
    final e = widget.existing;
    final note = _note.text.trim();
    final isFd = _type == InvestmentType.fixedDeposit;

    // A stock picked from the list is saved with the price it was listed at,
    // so Grow shows a value straight away. Otherwise it keeps the price it
    // already had unless the user typed one.
    final typedPrice = _num(_currentPrice);
    final fresh = _quote?.symbol == _symbol ? _quote : null;
    final double? price =
        isFd ? null : (typedPrice ?? fresh?.price ?? e?.currentPrice);

    final item = Investment(
      id: e?.id,
      type: _type,
      name: _name.text.trim(),
      symbol: _type == InvestmentType.stock ? _symbol : null,
      quantity: isFd ? 1 : _num(_quantity)!,
      buyPrice: _num(_buyPrice)!,
      currentPrice: price,
      priceUpdatedAt: (typedPrice != null || fresh != null)
          ? DateTime.now()
          : e?.priceUpdatedAt,
      interestRate: isFd ? _num(_rate) : null,
      startDate: _start,
      maturityDate: isFd ? _maturity : null,
      note: note.isEmpty ? null : note,
      createdAt: e?.createdAt ?? DateTime.now(),
      logoPath: fresh?.logoPath ?? e?.logoPath,
    );
    try {
      if (_editing) {
        await provider.update(item);
      } else {
        await provider.add(item);
        // Bring every stock's price up to date in the background.
        if (_type == InvestmentType.stock) provider.refreshPrices();
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text("Couldn't save. $err",
            style: GoogleFonts.inter(fontSize: 14)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    final divider = Divider(
        height: 1, thickness: 1, indent: 20, color: AppUi.border(context));
    void rebuild() => setState(() {});

    final qty = _type == InvestmentType.fixedDeposit ? 1.0 : _num(_quantity);
    final buy = _num(_buyPrice);
    final putIn = (qty != null && buy != null) ? qty * buy : null;
    final rate = _num(_rate);
    String? maturityLine;
    if (_type == InvestmentType.fixedDeposit &&
        buy != null &&
        rate != null &&
        _maturity != null &&
        _maturity!.isAfter(_start)) {
      final days = _maturity!.difference(_start).inDays;
      final interest = buy * rate / 100 * days / 365;
      maturityLine =
          'Pays ${money(buy + interest)} at maturity, ${money(interest)} in interest';
    }

    final rows = <Widget>[];
    void add(Widget w) {
      if (rows.isNotEmpty) rows.add(divider);
      rows.add(w);
    }

    switch (_type) {
      case InvestmentType.stock:
        add(FormPickerRow(
          leading: Icons.show_chart_rounded,
          label: 'Stock',
          value: _symbol == null
              ? 'Choose a stock'
              : '${_symbol!.split('.').first}  ·  ${_name.text}',
          muted: _symbol == null,
          onTap: _pickStock,
        ));
        add(FormInputRow(
          icon: Icons.stacked_bar_chart_rounded,
          label: 'Shares',
          controller: _quantity,
          wholeNumber: true,
          maxLength: 9,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.sell_outlined,
          label: _type.priceName,
          controller: _buyPrice,
          prefix: symbol,
          maxLength: 12,
          onChanged: rebuild,
        ));
      case InvestmentType.fixedDeposit:
        add(FormInputRow(
          icon: Icons.account_balance_rounded,
          label: 'Bank',
          controller: _name,
          text: true,
          hint: 'For example Sampath Bank',
          maxLength: 40,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.savings_outlined,
          label: _type.priceName,
          controller: _buyPrice,
          prefix: symbol,
          maxLength: 12,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.percent_rounded,
          label: 'Interest per year',
          controller: _rate,
          suffix: '%',
          maxLength: 6,
          onChanged: rebuild,
        ));
      case InvestmentType.gold:
        add(FormInputRow(
          icon: Icons.diamond_outlined,
          label: 'Name',
          controller: _name,
          text: true,
          hint: 'Gold',
          maxLength: 40,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.scale_outlined,
          label: _type.unitName,
          controller: _quantity,
          suffix: 'g',
          maxLength: 9,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.sell_outlined,
          label: _type.priceName,
          controller: _buyPrice,
          prefix: symbol,
          maxLength: 12,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.trending_up_rounded,
          label: 'Price per gram today',
          controller: _currentPrice,
          prefix: symbol,
          hint: 'Optional',
          maxLength: 12,
          onChanged: rebuild,
        ));
      case InvestmentType.unitTrust:
        add(FormInputRow(
          icon: Icons.pie_chart_outline_rounded,
          label: 'Fund',
          controller: _name,
          text: true,
          hint: 'For example Money Market Fund',
          maxLength: 40,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.stacked_bar_chart_rounded,
          label: _type.unitName,
          controller: _quantity,
          maxLength: 12,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.sell_outlined,
          label: _type.priceName,
          controller: _buyPrice,
          prefix: symbol,
          maxLength: 12,
          onChanged: rebuild,
        ));
        add(FormInputRow(
          icon: Icons.trending_up_rounded,
          label: 'Price per unit today',
          controller: _currentPrice,
          prefix: symbol,
          hint: 'Optional',
          maxLength: 12,
          onChanged: rebuild,
        ));
    }

    add(FormPickerRow(
      leading: Icons.event_rounded,
      label: _type == InvestmentType.fixedDeposit ? 'Start date' : 'Bought on',
      value: DateFormat('d MMM yyyy').format(_start),
      onTap: () => _pickDate(maturity: false),
    ));
    if (_type == InvestmentType.fixedDeposit) {
      add(FormPickerRow(
        leading: Icons.event_available_rounded,
        label: 'Maturity date',
        value: _maturity == null
            ? 'Optional'
            : DateFormat('d MMM yyyy').format(_maturity!),
        muted: _maturity == null,
        onTap: () => _pickDate(maturity: true),
      ));
    }
    add(FormInputRow(
      icon: Icons.notes_rounded,
      label: 'Note',
      controller: _note,
      text: true,
      hint: 'Optional',
      maxLength: 100,
      textInputAction: TextInputAction.done,
    ));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        centerTitle: true,
        title: Text(
          '${_editing ? 'Edit' : 'Add'} ${_type.singular.toLowerCase()}',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            ...rows,
            if (_type == InvestmentType.stock && _symbol != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: CompanyOverview(
                  symbol: _symbol!,
                  name: _name.text,
                  logoPath: _quote?.logoPath ?? widget.existing?.logoPath,
                ),
              ),
            if (_maturityProblem != null) FormErrorText(_maturityProblem!),
            if (putIn != null)
              FormHintText(
                'You put in ${money(putIn)}',
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              ),
            if (maturityLine != null)
              FormHintText(
                maturityLine,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              ),
            if (_type == InvestmentType.stock)
              const FormHintText(
                'Prices and company details come from the Colombo Stock Exchange and stay up to date while Grow is open.',
                padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
              ),
            if (_type == InvestmentType.fixedDeposit)
              const FormHintText(
                'Interest is worked out as simple interest by the day, which is how most banks pay a fixed deposit.',
                padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
              ),
          ],
        ),
      ),
      bottomNavigationBar: FormSaveButton(
        label: _editing ? 'Save changes' : 'Add to Grow',
        enabled: _valid,
        busy: _saving,
        onPressed: _save,
      ),
    );
  }
}

/// Searchable list of everything on the Colombo Stock Exchange.
class _StockPickerSheet extends StatefulWidget {
  final String? selected;
  const _StockPickerSheet({required this.selected});

  @override
  State<_StockPickerSheet> createState() => _StockPickerSheetState();
}

class _StockPickerSheetState extends State<_StockPickerSheet> {
  final _search = TextEditingController();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final provider = context.read<InvestmentProvider>();
    if (provider.listings.isNotEmpty) return;
    setState(() => _loading = true);
    await provider.ensureListings();
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InvestmentProvider>();
    final symbolText = context.watch<SettingsProvider>().currencySymbol;
    final q = _search.text.trim().toLowerCase();
    final all = provider.listings;
    final matches = q.isEmpty
        ? all
        : all
            .where((s) =>
                s.symbol.toLowerCase().contains(q) ||
                s.name.toLowerCase().contains(q))
            .toList();
    final shown = matches.take(60).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: FormSheet(
        title: 'Choose a stock',
        child: Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppUi.raised(context),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded,
                          color: AppUi.textSecondary(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _search,
                          autofocus: false,
                          textInputAction: TextInputAction.search,
                          style: GoogleFonts.inter(
                              fontSize: 16, color: AppUi.textPrimary(context)),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            hintText: 'Search by name or symbol',
                            hintStyle: GoogleFonts.inter(
                                fontSize: 16, color: AppUi.textHint(context)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_loading || provider.refreshing)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                )
              else if (all.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    children: [
                      Text(
                        provider.refreshError ??
                            'Could not get the list of stocks',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            fontSize: 15, color: AppUi.textSecondary(context)),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                )
              else if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text('No stock matches "${_search.text.trim()}"',
                      style: GoogleFonts.inter(
                          fontSize: 15, color: AppUi.textSecondary(context))),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final s = shown[i];
                      return FormSheetOption(
                        icon: Icons.show_chart_rounded,
                        color: AppUi.textSecondary(context),
                        leading: CompanyLogo(path: s.logoPath, ticker: s.ticker),
                        title: '${s.ticker}  ·  ${s.name}',
                        subtitle: CurrencyFormatter.format(s.price,
                            symbol: symbolText),
                        selected: s.symbol == widget.selected,
                        onTap: () => Navigator.pop(context, s),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
