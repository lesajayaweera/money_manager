import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../providers/sms_draft_provider.dart';
import '../widgets/ui_kit.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'compound_interest_screen.dart';
import 'financial_overview_screen.dart';
import 'goals_screen.dart';
import 'grow_screen.dart';
import 'lends_borrowed_screen.dart';
import 'monthly_plan_screen.dart';
import 'otn_screen.dart';
import 'settings_screen.dart';
import 'sms_capture_screen.dart';
import 'sms_review_inbox_screen.dart';
import 'wallets_screen.dart';

/// "More" tab: every feature that is not one of the main tabs, as a simple
/// grid of tiles (replaces the old side menu).
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final pendingSms = context.watch<SmsDraftProvider>().pendingCount;
    final smsEnabled = context.watch<SmsDraftProvider>().enabled;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Text(
              'More',
              style: GoogleFonts.inter(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: Theme.of(context).textTheme.titleLarge?.color,
              ),
            ),
            const SizedBox(height: 16),

            // Auto-capture status pill (like a live indicator).
            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: () => _open(
                  context,
                  pendingSms > 0
                      ? const SmsReviewInboxScreen()
                      : const SmsCaptureScreen(),
                ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppUi.card(context),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: AppUi.border(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded,
                          size: 18, color: AppUi.textPrimary(context)),
                      const SizedBox(width: 6),
                      Text(
                        'Auto Capture',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: smsEnabled
                              ? AppColors.income
                              : AppUi.textHint(context),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        pendingSms > 0
                            ? '$pendingSms to review'
                            : (smsEnabled ? 'On' : 'Off'),
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: smsEnabled
                              ? AppColors.income
                              : AppUi.textHint(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SectionHeader('Money'),
            _TileGrid(tiles: [
              _Tile(Icons.account_balance_wallet_rounded, 'Accounts',
                  () => _open(context, const WalletsScreen())),
              _Tile(Icons.donut_large_rounded, 'Budgets',
                  () => _open(context, const BudgetsScreen())),
              _Tile(Icons.flag_rounded, 'Goals',
                  () => _open(context, const GoalsScreen())),
              _Tile(Icons.swap_horiz_rounded, 'Lends & Borrowed',
                  () => _open(context, const LendsBorrowedScreen(initialIndex: 0))),
            ]),

            const SectionHeader('Plan & grow'),
            _TileGrid(tiles: [
              _Tile(Icons.payments_rounded, 'Salary Planner',
                  () => _open(context, const MonthlyPlanScreen())),
              _Tile(Icons.query_stats_rounded, 'Net Worth',
                  () => _open(context, const FinancialOverviewScreen())),
              _Tile(Icons.timer_outlined, 'OT & Salary',
                  () => _open(context, const OtnScreen())),
              _Tile(Icons.show_chart_rounded, 'Grow',
                  () => _open(context, const GrowScreen())),
              _Tile(Icons.trending_up_rounded, 'Compound Interest',
                  () => _open(context, const CompoundInterestScreen())),
              _Tile(Icons.category_rounded, 'Categories',
                  () => _open(context, const CategoriesScreen())),
            ]),

            const SectionHeader('App'),
            _TileGrid(tiles: [
              _Tile(
                Icons.sms_rounded,
                'Auto Capture',
                // Always the capture settings (scan history, banks); the
                // status pill above opens the drafts to review.
                () => _open(context, const SmsCaptureScreen()),
                badge: pendingSms,
              ),
              _Tile(Icons.settings_rounded, 'Settings',
                  () => _open(context, const SettingsScreen())),
            ]),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'Moneygrow · v1.0.0',
                style: GoogleFonts.inter(
                    fontSize: 12, color: AppUi.textHint(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;
  const _Tile(this.icon, this.label, this.onTap, {this.badge = 0});
}

class _TileGrid extends StatelessWidget {
  final List<_Tile> tiles;
  const _TileGrid({required this.tiles});

  @override
  Widget build(BuildContext context) {
    // Tall enough for the icon plus a two-line label at the user's font size.
    final labelHeight = MediaQuery.textScalerOf(context).scale(14.5) * 1.2 * 2;
    return LayoutBuilder(builder: (context, constraints) {
      final width = (constraints.maxWidth - 12) / 2;
      final minHeight = 16 * 2 + 26 + 12 + labelHeight + 4;
      return GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent:
              width / 1.55 > minHeight ? width / 1.55 : minHeight,
        ),
        children: tiles.map((t) => _TileCard(tile: t)).toList(),
      );
    });
  }
}

class _TileCard extends StatelessWidget {
  final _Tile tile;
  const _TileCard({required this.tile});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: tile.onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(tile.icon, size: 26, color: AppUi.textPrimary(context)),
                  const Spacer(),
                  if (tile.badge > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${tile.badge}',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                tile.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  height: 1.2,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: AppUi.textPrimary(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
