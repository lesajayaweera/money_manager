import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../widgets/ui_kit.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/wallet_model.dart';
import '../providers/settings_provider.dart';
import '../providers/wallet_provider.dart';
import 'add_edit_wallet_screen.dart';
import 'wallet_detail_screen.dart';

class WalletsScreen extends StatefulWidget {
  const WalletsScreen({super.key});

  @override
  State<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends State<WalletsScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WalletProvider>().loadWallets();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(),
      body: Consumer<WalletProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.wallets.isEmpty) {
            return Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => provider.loadWallets(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                    child: _WalletSummary(provider: provider),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SectionHeader(
                    'Your accounts',
                    padding: EdgeInsets.fromLTRB(24, 28, 24, 12),
                  ),
                ),
                if (provider.wallets.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _EmptyWallets(onAdd: _openAddWallet),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _WalletTile(
                            wallet: provider.wallets[index],
                            onTap: () =>
                                _openWalletDetail(provider.wallets[index]),
                          ),
                        ),
                        childCount: provider.wallets.length,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddWallet,
        elevation: 4,
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      leading: roundBackButton(context),
      title: Text(
        'Accounts',
        style: GoogleFonts.inter(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).textTheme.titleLarge?.color ?? Colors.white,
        ),
      ),
    );
  }

  Future<void> _openAddWallet() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AddEditWalletScreen()),
    );
    if (result == true && mounted) {
      context.read<WalletProvider>().loadWallets();
    }
  }

  void _openWalletDetail(WalletModel wallet) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WalletDetailScreen(wallet: wallet)),
    );
  }
}

// ─── Summary ───────────────────────────────────────────────────────────────────

/// Plain total at the top: grey label, big balance, quiet count.
class _WalletSummary extends StatelessWidget {
  final WalletProvider provider;
  const _WalletSummary({required this.provider});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final count = provider.activeWalletCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Total balance',
          style: GoogleFonts.inter(
            fontSize: 15,
            color: AppUi.textSecondary(context),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            CurrencyFormatter.format(provider.totalBalance,
                symbol: settings.currencySymbol),
            maxLines: 1,
            softWrap: false,
            style: GoogleFonts.inter(
              fontSize: 38,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: AppUi.textPrimary(context),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          count == 1 ? '1 account' : '$count accounts',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: AppUi.textSecondary(context),
          ),
        ),
      ],
    );
  }
}

// ─── Account Card ──────────────────────────────────────────────────────────────

/// Account card: round icon, name with "8254 • HNB" under it, and the
/// balance large below.
class _WalletTile extends StatelessWidget {
  final WalletModel wallet;
  final VoidCallback onTap;
  const _WalletTile({required this.wallet, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final status = wallet.status;
    final money = CurrencyFormatter.format(wallet.balance,
        symbol: settings.currencySymbol);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(18, 18, 12, 20),
          decoration: AppUi.cardDecoration(context),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AccountBadge(wallet: wallet),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                wallet.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: AppUi.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                wallet.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 14,
                                  color: AppUi.textSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              status == WalletStatus.installment
                                  ? '$money due'
                                  : money,
                              maxLines: 1,
                              softWrap: false,
                              style: GoogleFonts.inter(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.4,
                                color: AppUi.textPrimary(context),
                              ),
                            ),
                          ),
                        ),
                        // Only flag accounts that aren't simply available.
                        if (status != WalletStatus.available) ...[
                          const SizedBox(width: 10),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              status.displayName,
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: status.color,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppUi.textHint(context),
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round badge with the account's icon in its colour.
class AccountBadge extends StatelessWidget {
  final WalletModel wallet;
  final double size;
  const AccountBadge({super.key, required this.wallet, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: wallet.color.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: Icon(wallet.icon, color: wallet.color, size: size * 0.5),
    );
  }
}

// ─── Empty State ───────────────────────────────────────────────────────────────

class _EmptyWallets extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyWallets({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: EmptyHero(
        emoji: '👛',
        title: 'No accounts yet',
        message: 'Add a bank account, card or cash wallet.\n'
            'Bank accounts also appear on their own from bank SMS.',
        actionLabel: 'Add account',
        onAction: onAdd,
      ),
    );
  }
}
