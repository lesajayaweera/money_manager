import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/preference_keys.dart';
import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/sms_draft_model.dart';
import '../models/transaction_model.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/sms_draft_provider.dart';
import '../services/sms_capture_service.dart';
import '../services/sms_parser.dart';
import '../widgets/form_rows.dart';
import '../widgets/sms_message_card.dart';
import '../widgets/ui_kit.dart';

/// First-run tour: what Moneygrow does with bank texts, that it all stays
/// on the phone, the currency to use, and turning on Auto Capture.
///
/// [replay] opens it again from Settings; finishing then just closes it.
class OnboardingScreen extends StatefulWidget {
  final bool replay;
  const OnboardingScreen({super.key, this.replay = false});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Step { welcome, demo, privacy, currency, capture, done }

const _currencies = [
  ('Rs.', 'Sri Lankan rupee', 'LKR'),
  ('₹', 'Indian rupee', 'INR'),
  (r'$', 'US dollar', 'USD'),
  ('€', 'Euro', 'EUR'),
  ('£', 'British pound', 'GBP'),
  ('¥', 'Japanese yen', 'JPY'),
  ('AED', 'UAE dirham', 'AED'),
];

/// A made-up bank alert in HNB's layout, run through the real parser on
/// the demo page so the draft shown is exactly what the app would make.
const _sampleSms = 'HNB SMS ALERT: PURCHASE, Debit account:2210***4821,'
    'Location:KEELLS SUPER NUGEGODA, LK,Amount(Approx.):2450.00 LKR,'
    'Av.Bal:38120.50 LKR,Date:05.12.26,Time:18:42';

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final _pages = PageController();
  late final AnimationController _demo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  int _index = 0;
  late String _currency;
  bool _captureSupported = true;
  bool _captureOn = false;
  bool _asking = false;

  _Step get _step => _Step.values[_index];

  @override
  void initState() {
    super.initState();
    _currency = context.read<SettingsProvider>().currencySymbol;
    _captureOn = context.read<SmsDraftProvider>().enabled;
    _checkCapture();
  }

  Future<void> _checkCapture() async {
    final supported = await SmsCaptureService.isSupported();
    final granted = await SmsCaptureService.permissionStatus() == 'granted';
    if (!mounted) return;
    setState(() {
      _captureSupported = supported;
      _captureOn = _captureOn && granted;
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _demo.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    setState(() => _index = index);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    if (_Step.values[index] == _Step.demo) _demo.forward(from: 0);
  }

  Future<void> _next() async {
    if (_step == _Step.currency) {
      await context.read<SettingsProvider>().setCurrencySymbol(_currency);
    }
    if (_step == _Step.done) return _finish();
    _goTo(_index + 1);
  }

  void _back() {
    if (_index > 0) _goTo(_index - 1);
  }

  Future<void> _allowSms() async {
    if (_asking) return;
    setState(() => _asking = true);
    final sms = context.read<SmsDraftProvider>();
    final granted = await SmsCaptureService.requestSmsPermission();
    if (granted) {
      await sms.setEnabled(true);
      // Finding the banks scans the inbox; let it run in the background.
      sms.detectBanks(force: true);
      HapticFeedback.lightImpact();
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      _captureOn = granted;
    });
    if (granted) {
      _goTo(_index + 1);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'SMS access wasn\'t allowed. You can turn it on later in More',
          style: GoogleFonts.inter(fontSize: 14),
        ),
      ));
    }
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferenceKeys.hasShownInitialSplash, true);
    if (!mounted) return;
    if (widget.replay) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacementNamed('/main');
    }
  }

  String get _primaryLabel => switch (_step) {
        _Step.welcome => 'Get Started',
        _Step.capture => !_captureSupported || _captureOn
            ? 'Continue'
            : 'Allow SMS Access',
        _Step.done => widget.replay ? 'Done' : 'Start Tracking',
        _ => 'Continue',
      };

  @override
  Widget build(BuildContext context) {
    final askingForSms =
        _step == _Step.capture && _captureSupported && !_captureOn;

    return PopScope(
      canPop: _index == 0 || widget.replay,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopBar(
                step: _index,
                steps: _Step.values.length,
                onBack: _index > 0
                    ? _back
                    : (widget.replay ? () => Navigator.pop(context) : null),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    const _WelcomePage(),
                    _DemoPage(animation: _demo),
                    const _PrivacyPage(),
                    _CurrencyPage(
                      selected: _currency,
                      onSelect: (c) => setState(() => _currency = c),
                    ),
                    _CapturePage(
                      supported: _captureSupported,
                      on: _captureOn,
                    ),
                    _DonePage(
                      currency: _currency,
                      captureOn: _captureOn,
                    ),
                  ],
                ),
              ),
              FormSaveButton(
                label: _primaryLabel,
                enabled: true,
                busy: _asking,
                onPressed: askingForSms ? _allowSms : _next,
              ),
              // Keeps the primary button in the same place on every page.
              SizedBox(
                height: 48,
                child: askingForSms
                    ? Center(
                        child: TextButton(
                          onPressed: _asking ? null : _next,
                          style: TextButton.styleFrom(
                            foregroundColor: AppUi.textSecondary(context),
                            minimumSize: const Size(120, 44),
                          ),
                          child: Text('Not Now',
                              style: GoogleFonts.inter(
                                  fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      )
                    : null,
              ),
              SizedBox(height: MediaQuery.of(context).padding.bottom),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Chrome ──────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final int step;
  final int steps;
  final VoidCallback? onBack;

  const _TopBar({required this.step, required this.steps, this.onBack});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: onBack == null
                  ? null
                  : IconButton(
                      tooltip: 'Back',
                      style: AppUi.roundIconStyle(context),
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: onBack,
                    ),
            ),
            const SizedBox(width: 16),
            // One segment per page after the welcome.
            Expanded(
              child: AnimatedOpacity(
                opacity: step == 0 ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: Semantics(
                  label: 'Step $step of ${steps - 1}',
                  child: Row(
                    children: [
                      for (var i = 1; i < steps; i++) ...[
                        if (i > 1) const SizedBox(width: 4),
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            height: 4,
                            decoration: BoxDecoration(
                              color: i <= step
                                  ? AppColors.primary
                                  : AppUi.raised(context),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 60),
          ],
        ),
      ),
    );
  }
}

class _PageText extends StatelessWidget {
  final String title;
  final String body;
  const _PageText({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          body,
          style: GoogleFonts.inter(
            fontSize: 16,
            height: 1.45,
            color: AppUi.textSecondary(context),
          ),
        ),
      ],
    );
  }
}

/// Scrolls when the text is enlarged, otherwise sits still.
class _Page extends StatelessWidget {
  final List<Widget> children;
  const _Page({required this.children});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: children,
    );
  }
}

// ─── Welcome ─────────────────────────────────────────────────────────────────

class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    final cats = context.watch<CategoryProvider>();
    AppCategory? find(String name, CategoryType t) => cats.findByName(name, t);

    final shopping = find('Shopping', CategoryType.expense);
    final salary = find('Salary', CategoryType.income);

    return _Page(children: [
      Text(
        'Moneygrow',
        style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
      ),
      const SizedBox(height: 12),
      const _PageText(
        title: 'Your bank texts, turned into a record of your money',
        body: 'Moneygrow reads the payment alerts your bank sends and lists '
            'each one as a transaction for you to check.',
      ),
      const SizedBox(height: 32),
      // A slice of the real app: what a few days look like once captured.
      Container(
        decoration: AppUi.cardDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _PreviewRow(
              icon: shopping?.icon ?? Icons.shopping_bag_rounded,
              color: shopping?.color ?? AppColors.catOther,
              title: 'KEELLS SUPER',
              detail: 'HNB · ••4821 · Shopping',
              amount: money(2450),
            ),
            _divider(context),
            _PreviewRow(
              icon: salary?.icon ?? Icons.payments_rounded,
              color: salary?.color ?? AppColors.income,
              title: 'Salary',
              detail: 'BOC · ••3307 · Salary',
              amount: '+${money(185000)}',
              income: true,
            ),
            _divider(context),
            _PreviewRow(
              icon: Icons.swap_horiz_rounded,
              color: AppColors.catOther,
              title: 'Cash withdrawal',
              detail: 'BOC · ••3307',
              amount: money(10000),
            ),
          ],
        ),
      ),
    ]);
  }
}

Widget _divider(BuildContext context) => Divider(
    height: 1, thickness: 1, indent: 76, color: AppUi.border(context));

class _PreviewRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  final String amount;
  final bool income;

  const _PreviewRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    required this.amount,
    this.income = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          CategoryBadge(icon: icon, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The amount shares the title's line only, so the detail
                // below it has the full width on narrow screens.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AppUi.textPrimary(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      amount,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: income
                            ? (AppUi.isDark(context)
                                ? AppColors.income
                                : const Color(0xFF00775F))
                            : AppUi.textPrimary(context),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 14, color: AppUi.textSecondary(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Demo: a text becomes a draft ────────────────────────────────────────────

class _DemoPage extends StatelessWidget {
  final Animation<double> animation;
  const _DemoPage({required this.animation});

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final parsed = SmsParser.parse(
      sender: 'HNB',
      body: _sampleSms,
      receivedAt: DateTime(2026, 12, 5, 18, 42),
    );
    final title = parsed.matched ? parsed.title : 'Keells Super Nugegoda';
    final amount = parsed.matched ? parsed.amount : 2450.0;
    final category = parsed.matched ? parsed.category : 'Food';
    final cat = context
        .watch<CategoryProvider>()
        .findByName(category, CategoryType.expense);

    final draft = SmsDraftModel(
      sender: 'HNB',
      bank: 'HNB',
      rawBody: _sampleSms,
      originalBody: _sampleSms,
      title: title,
      amount: amount,
      txType: TransactionType.expense,
      category: category,
      accountLast4: '4821',
      transactionDate: DateTime(2026, 12, 5, 18, 42),
      dedupKey: 'onboarding-demo',
    );

    return _Page(children: [
      const _PageText(
        title: 'Each payment text becomes a draft',
        body: 'You check it, change the category if you like, and save. '
            'Nothing is added to your records until you do.',
      ),
      const SizedBox(height: 32),
      _Reveal(
        animation: animation,
        from: 0,
        child: SmsMessageCard(draft: draft),
      ),
      _Reveal(
        animation: animation,
        from: 0.35,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: Icon(Icons.arrow_downward_rounded,
                size: 20, color: AppUi.textSecondary(context)),
          ),
        ),
      ),
      _Reveal(
        animation: animation,
        from: 0.55,
        child: Container(
          decoration: AppUi.cardDecoration(context),
          clipBehavior: Clip.antiAlias,
          child: _PreviewRow(
            icon: cat?.icon ?? Icons.more_horiz_rounded,
            color: cat?.color ?? AppColors.catOther,
            title: title,
            detail: 'HNB · ••4821 · $category',
            amount: CurrencyFormatter.format(amount, symbol: symbol),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _Reveal(
        animation: animation,
        from: 0.75,
        child: const FormHintText(
          'Works with HNB, BOC, Commercial Bank, Sampath, NDB, Seylan, DFCC, '
          'Pan Asia and other banks and wallets in Sri Lanka',
          padding: EdgeInsets.symmetric(horizontal: 4),
        ),
      ),
    ]);
  }
}

/// Fades and lifts [child] in once [animation] passes [from].
class _Reveal extends StatelessWidget {
  final Animation<double> animation;
  final double from;
  final Widget child;

  const _Reveal({
    required this.animation,
    required this.from,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = CurvedAnimation(
      parent: animation,
      curve: Interval(from, (from + 0.3).clamp(0, 1), curve: Curves.easeOut),
    );
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) => Opacity(
        opacity: t.value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - t.value)),
          child: child,
        ),
      ),
    );
  }
}

// ─── Privacy ─────────────────────────────────────────────────────────────────

class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  @override
  Widget build(BuildContext context) {
    return _Page(children: [
      const _PageText(
        title: 'It all stays on this phone',
        body: 'Moneygrow has no servers to send your messages to. Your '
            'records live in the app, on this device.',
      ),
      const SizedBox(height: 32),
      Container(
        decoration: AppUi.cardDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            const _FactRow(
              icon: Icons.person_off_outlined,
              title: 'No account or sign-in',
              body: 'Open the app and start; there\'s nothing to register',
            ),
            _divider(context),
            const _FactRow(
              icon: Icons.phonelink_lock_outlined,
              title: 'Messages are read on the phone',
              body: 'Bank texts are never uploaded or shared',
            ),
            _divider(context),
            const _FactRow(
              icon: Icons.block_outlined,
              title: 'Codes and adverts are skipped',
              body: 'OTP codes and bank promotions never become drafts',
            ),
          ],
        ),
      ),
    ]);
  }
}

class _FactRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _FactRow({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppUi.raised(context),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: AppUi.textSecondary(context)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppUi.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    height: 1.35,
                    color: AppUi.textSecondary(context),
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

// ─── Currency ────────────────────────────────────────────────────────────────

class _CurrencyPage extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;

  const _CurrencyPage({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return _Page(children: [
      const _PageText(
        title: 'Which currency do you use?',
        body: 'Amounts across the app are shown in it. You can change it '
            'later in Settings.',
      ),
      const SizedBox(height: 32),
      Container(
        decoration: AppUi.cardDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < _currencies.length; i++) ...[
              if (i > 0) _divider(context),
              _CurrencyRow(
                symbol: _currencies[i].$1,
                name: _currencies[i].$2,
                code: _currencies[i].$3,
                selected: _currencies[i].$1 == selected,
                onTap: () => onSelect(_currencies[i].$1),
              ),
            ],
          ],
        ),
      ),
    ]);
  }
}

class _CurrencyRow extends StatelessWidget {
  final String symbol;
  final String name;
  final String code;
  final bool selected;
  final VoidCallback onTap;

  const _CurrencyRow({
    required this.symbol,
    required this.name,
    required this.code,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: '$name, $code',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppUi.raised(context),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  symbol,
                  style: GoogleFonts.inter(
                    fontSize: symbol.length > 2 ? 12 : 16,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  name,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppUi.textPrimary(context),
                  ),
                ),
              ),
              Text(
                code,
                style: GoogleFonts.inter(
                    fontSize: 14, color: AppUi.textSecondary(context)),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 24,
                child: selected
                    ? Icon(Icons.check_rounded,
                        size: 22, color: AppColors.primary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Auto Capture ────────────────────────────────────────────────────────────

class _CapturePage extends StatelessWidget {
  final bool supported;
  final bool on;

  const _CapturePage({required this.supported, required this.on});

  @override
  Widget build(BuildContext context) {
    if (!supported) {
      return const _Page(children: [
        _PageText(
          title: 'Auto Capture needs Android',
          body: 'Reading bank texts only works on Android phones. You can '
              'still add every transaction yourself.',
        ),
      ]);
    }
    return _Page(children: [
      _PageText(
        title: on ? 'Auto Capture is on' : 'Turn on Auto Capture',
        body: on
            ? 'Payments from your bank texts will wait in your Review '
                'Inbox for you to save.'
            : 'Moneygrow needs permission to read SMS. It only looks at '
                'messages from banks and wallets.',
      ),
      const SizedBox(height: 32),
      Container(
        decoration: AppUi.cardDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            const _FactRow(
              icon: Icons.inbox_outlined,
              title: 'Drafts wait for you',
              body: 'Each payment shows up in the Review Inbox to save',
            ),
            _divider(context),
            const _FactRow(
              icon: Icons.account_balance_outlined,
              title: 'Your banks are found for you',
              body: 'Accounts are created from the texts, one per card '
                  'or account number',
            ),
            _divider(context),
            const _FactRow(
              icon: Icons.toggle_off_outlined,
              title: 'Off whenever you like',
              body: 'Turn it off any time in More, then Auto Capture',
            ),
          ],
        ),
      ),
    ]);
  }
}

// ─── Done ────────────────────────────────────────────────────────────────────

class _DonePage extends StatelessWidget {
  final String currency;
  final bool captureOn;

  const _DonePage({required this.currency, required this.captureOn});

  @override
  Widget build(BuildContext context) {
    final c = _currencies.where((c) => c.$1 == currency).firstOrNull;
    return _Page(children: [
      const _PageText(
        title: 'You\'re set',
        body: 'Add a transaction with the + button, or save the drafts '
            'your bank texts create.',
      ),
      const SizedBox(height: 32),
      Container(
        decoration: AppUi.cardDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _SummaryRow(
              label: 'Currency',
              value: c == null ? currency : '${c.$2} (${c.$1})',
            ),
            _divider(context),
            _SummaryRow(
              label: 'Auto Capture',
              value: captureOn ? 'On' : 'Off',
            ),
          ],
        ),
      ),
      if (!captureOn)
        const FormHintText(
          'You can turn on Auto Capture later in More',
          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
        ),
    ]);
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textSecondary(context)),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppUi.textPrimary(context),
            ),
          ),
        ],
      ),
    );
  }
}
