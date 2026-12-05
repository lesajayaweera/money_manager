import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/otn_models.dart';
import '../providers/otn_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'add_work_log_screen.dart';
import 'otn_setup_screen.dart';

/// Work days, overtime and the take-home pay they add up to, one month at a
/// time. Reads like a timesheet and a payslip: the month as a grid of days,
/// hours in plain rows, and pay as ruled earnings and deductions.
class OtnScreen extends StatefulWidget {
  const OtnScreen({super.key});

  @override
  State<OtnScreen> createState() => _OtnScreenState();
}

class _OtnScreenState extends State<OtnScreen>
    with SingleTickerProviderStateMixin {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late final TabController _tabController;

  /// The six months ending with this one.
  late final List<DateTime> _months;

  static const _tabs = ['Overview', 'Daily Log', 'Payslip', 'Setup'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() => setState(() {}));
    final now = DateTime.now();
    _months = List.generate(6, (i) => DateTime(now.year, now.month - 5 + i));
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  Future<void> _openAdd({WorkLogEntry? existing, DateTime? forDate}) async {
    // New days start on the tapped day, today in this month, or the 1st of
    // an earlier month.
    final start = forDate ?? (_isCurrentMonth ? DateTime.now() : _month);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: AddWorkLogScreen(existing: existing, initialMonth: start),
      ),
    );
  }

  Future<void> _openDay(DateTime date, WorkLogEntry? entry) =>
      entry != null ? _openAdd(existing: entry) : _openAdd(forDate: date);

  Future<void> _deleteEntry(WorkLogEntry entry) async {
    final day = DateFormat('EEE d MMM')
        .format(DateTime(entry.year, entry.month, entry.day));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppUi.card(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete $day?',
            style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context))),
        content: Text(
          'The ${entry.status.label.toLowerCase()} entry for this day will be '
          'removed from the month.',
          style: GoogleFonts.inter(
              fontSize: 15, color: AppUi.textSecondary(context)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(
                    fontSize: 15, color: AppUi.textPrimary(context))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text('Delete',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.errorText(context))),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<OtnProvider>().deleteEntry(entry.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onSetup = _tabController.index == 3;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      floatingActionButton: onSetup
          ? null
          : FloatingActionButton(
              tooltip: 'Log a day',
              onPressed: () => _openAdd(),
              elevation: 2,
              highlightElevation: 4,
              shape: const CircleBorder(),
              child: const Icon(Icons.add_rounded, size: 28),
            ),
      body: Consumer<OtnProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.entries.isEmpty) {
            return Center(
                child: CircularProgressIndicator(color: AppColors.primary));
          }
          final stats = provider.statsForMonth(_month.year, _month.month);
          final entries = provider.entriesForMonth(_month.year, _month.month);
          final pay = _Payslip(stats, provider.settings);
          return NestedScrollView(
            headerSliverBuilder: (context, _) => [_buildAppBar(context)],
            body: TabBarView(
              controller: _tabController,
              children: [
                _OverviewTab(
                  stats: stats,
                  entries: entries,
                  month: _month,
                  pay: pay,
                  isCurrentMonth: _isCurrentMonth,
                  onOpenDay: _openDay,
                ),
                _DailyLogTab(
                  stats: stats,
                  entries: entries,
                  month: _month,
                  onEdit: (e) => _openAdd(existing: e),
                  onDelete: _deleteEntry,
                ),
                _PayslipTab(
                  stats: stats,
                  settings: provider.settings,
                  month: _month,
                  pay: pay,
                ),
                const OtnSetupScreen(),
              ],
            ),
          );
        },
      ),
    );
  }

  SliverAppBar _buildAppBar(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      leadingWidth: 64,
      leading: Center(child: roundBackButton(context)),
      centerTitle: true,
      title: Text(
        'OT & Salary',
        style: GoogleFonts.inter(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppUi.textPrimary(context),
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(104),
        child: Column(
          children: [
            _MonthChips(
              months: _months,
              selected: _month,
              onChanged: (m) => setState(() => _month = m),
            ),
            _TabStrip(
              labels: _tabs,
              index: _tabController.index,
              onTap: _tabController.animateTo,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Shared pieces
// ─────────────────────────────────────────────────────────────────────────────

String _hours(double h) =>
    '${h == h.truncateToDouble() ? h.toStringAsFixed(0) : h.toStringAsFixed(1)}h';

String _clock(String? t) {
  if (t == null || t.isEmpty) return '--:--';
  final parts = t.split(':');
  if (parts.length != 2) return t;
  final hour = int.tryParse(parts[0]) ?? 0;
  final min = int.tryParse(parts[1]) ?? 0;
  final period = hour >= 12 ? 'PM' : 'AM';
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${min.toString().padLeft(2, '0')} $period';
}

const _tabular = [FontFeature.tabularFigures()];

/// The month's pay worked out once from the Setup values, so the overview
/// and the payslip always show the same figures.
class _Payslip {
  final double basic;
  final double overtime;
  final double allowances;
  final double gross;
  final double processing;
  final double epf;
  final double etf;
  final double otherDeductions;
  final double deductions;
  final double net;

  factory _Payslip(OtnMonthStats stats, OtnSettings s) {
    final basic = s.basicSalary;
    final overtime = stats.otHours * s.overtimeRatePerHour;
    final allowances = s.allowances.fold<double>(0, (t, a) => t + a.amount);
    final epfBase = basic +
        s.allowances
            .where((a) => a.epfEligible)
            .fold<double>(0, (t, a) => t + a.amount);
    final epf = epfBase * (s.epfRate / 100);
    final etf = epfBase * (s.etfRate / 100);
    final other = s.deductions.fold<double>(0, (t, d) => t + d.amount);
    final gross = basic + overtime + allowances;
    final deductions = s.processing + epf + etf + other;
    return _Payslip._(basic, overtime, allowances, gross, s.processing, epf,
        etf, other, deductions, gross - deductions);
  }

  const _Payslip._(
      this.basic,
      this.overtime,
      this.allowances,
      this.gross,
      this.processing,
      this.epf,
      this.etf,
      this.otherDeductions,
      this.deductions,
      this.net);
}

/// Flat card used across the tabs: surface fill and a hairline, no shadow.
class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const _Card({
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: AppUi.cardDecoration(context),
      child: child,
    );
  }
}

class _CardTitle extends StatelessWidget {
  final String text;
  final String? caption;
  const _CardTitle(this.text, {this.caption});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text,
            style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context))),
        if (caption != null) ...[
          const SizedBox(height: 2),
          Text(caption!,
              style: GoogleFonts.inter(
                  fontSize: 13, color: AppUi.textSecondary(context))),
        ],
      ],
    );
  }
}

class _MonthChips extends StatelessWidget {
  final List<DateTime> months;
  final DateTime selected;
  final ValueChanged<DateTime> onChanged;

  const _MonthChips({
    required this.months,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        scrollDirection: Axis.horizontal,
        reverse: true,
        itemCount: months.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final m = months[months.length - 1 - i];
          final on = m.year == selected.year && m.month == selected.month;
          final label = m.year == DateTime.now().year
              ? DateFormat('MMMM').format(m)
              : DateFormat('MMM yyyy').format(m);
          return Semantics(
            button: true,
            selected: on,
            child: Material(
              color: on ? AppUi.textPrimary(context) : AppUi.raised(context),
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onChanged(m),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                    child: Text(
                      label,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                        color: on
                            ? AppUi.card(context)
                            : AppUi.textSecondary(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;

  const _TabStrip({
    required this.labels,
    required this.index,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppUi.border(context))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == index,
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: i == index
                              ? AppColors.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight:
                              i == index ? FontWeight.w600 : FontWeight.w500,
                          color: i == index
                              ? AppUi.textPrimary(context)
                              : AppUi.textSecondary(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final int count;
  final bool hollow;

  const _LegendDot({
    required this.color,
    required this.label,
    required this.count,
    this.hollow = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: hollow ? AppUi.raised(context) : color,
            shape: BoxShape.circle,
            border:
                hollow ? Border.all(color: AppUi.textHint(context)) : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 13, color: AppUi.textSecondary(context))),
        const SizedBox(width: 4),
        Text('$count',
            style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
                fontFeatures: _tabular)),
      ],
    );
  }
}

/// The four day types with their counts, plus the days not logged yet.
class _DayLegend extends StatelessWidget {
  final OtnMonthStats stats;
  final int unlogged;
  const _DayLegend({required this.stats, required this.unlogged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _LegendDot(
            color: WorkStatus.worked.color,
            label: 'Worked',
            count: stats.workedDays),
        _LegendDot(
            color: WorkStatus.leave.color,
            label: 'Leave',
            count: stats.leaveDays),
        _LegendDot(
            color: WorkStatus.noPay.color,
            label: 'No pay',
            count: stats.noPayDays),
        _LegendDot(
            color: WorkStatus.holiday.color,
            label: 'Holiday',
            count: stats.holidays),
        if (unlogged > 0)
          _LegendDot(
              color: Colors.transparent,
              label: 'Not logged',
              count: unlogged,
              hollow: true),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Overview
// ─────────────────────────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  final OtnMonthStats stats;
  final List<WorkLogEntry> entries;
  final DateTime month;
  final _Payslip pay;
  final bool isCurrentMonth;
  final Future<void> Function(DateTime, WorkLogEntry?) onOpenDay;

  const _OverviewTab({
    required this.stats,
    required this.entries,
    required this.month,
    required this.pay,
    required this.isCurrentMonth,
    required this.onOpenDay,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final byDay = {for (final e in entries) e.day: e};
    final logged =
        stats.workedDays + stats.leaveDays + stats.noPayDays + stats.holidays;
    // Only days up to today can be missing.
    final lastDay = isCurrentMonth ? now.day : daysInMonth;
    final future = DateTime(month.year, month.month).isAfter(now);
    final unlogged = future
        ? 0
        : List.generate(lastDay, (i) => i + 1)
            .where((d) => !byDay.containsKey(d))
            .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        _SummaryCard(
          stats: stats,
          month: month,
          logged: logged,
          daysInMonth: daysInMonth,
          pay: pay,
        ),
        if (isCurrentMonth) ...[
          const SizedBox(height: 12),
          _TodayCard(
            now: now,
            entry: byDay[now.day],
            onTap: () => onOpenDay(now, byDay[now.day]),
          ),
        ],
        const SizedBox(height: 12),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _CardTitle('Days', caption: 'Tap a day to log or edit it'),
              const SizedBox(height: 16),
              _MonthCalendar(
                month: month,
                byDay: byDay,
                onTapDay: onOpenDay,
              ),
              const SizedBox(height: 16),
              _DayLegend(stats: stats, unlogged: unlogged),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _HoursCard(stats: stats),
        if (stats.workedEntries.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CardTitle('Daily hours',
                    caption: 'Above the line is overtime, past a '
                        '${stats.standardHoursPerDay}h day'),
                const SizedBox(height: 16),
                _DailyHoursChart(
                  daysInMonth: daysInMonth,
                  entries: stats.workedEntries,
                  standard: stats.standardHoursPerDay.toDouble(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final OtnMonthStats stats;
  final DateTime month;
  final int logged;
  final int daysInMonth;
  final _Payslip pay;

  const _SummaryCard({
    required this.stats,
    required this.month,
    required this.logged,
    required this.daysInMonth,
    required this.pay,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(DateFormat('MMMM yyyy').format(month),
              caption: '$logged of $daysInMonth days logged'),
          const SizedBox(height: 20),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _Figure(
                      value: '${stats.workedDays}', label: 'Days worked'),
                ),
                VerticalDivider(
                    width: 32, thickness: 1, color: AppUi.border(context)),
                Expanded(
                  child: _Figure(
                      value: _hours(stats.otHours), label: 'Overtime'),
                ),
              ],
            ),
          ),
          if (pay.net > 0) ...[
            const SizedBox(height: 20),
            Divider(height: 1, thickness: 1, color: AppUi.border(context)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text('Estimated take-home pay',
                      style: GoogleFonts.inter(
                          fontSize: 15, color: AppUi.textSecondary(context))),
                ),
                Text(
                  CurrencyFormatter.format(pay.net, symbol: symbol),
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                    fontFeatures: _tabular,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String value;
  final String label;
  const _Figure({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: GoogleFonts.inter(
              fontSize: 40,
              fontWeight: FontWeight.w600,
              height: 1.1,
              color: AppUi.textPrimary(context),
              fontFeatures: _tabular,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 14, color: AppUi.textSecondary(context))),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  final DateTime now;
  final WorkLogEntry? entry;
  final VoidCallback onTap;

  const _TodayCard({
    required this.now,
    required this.entry,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final String main;
    if (e == null) {
      main = 'Not logged yet';
    } else if (e.status == WorkStatus.worked) {
      main = '${_clock(e.inTime)} – ${_clock(e.outTime)}';
    } else {
      main = e.status.label;
    }

    return Semantics(
      button: true,
      label: 'Today, $main. ${e == null ? 'Log today' : 'Edit today'}',
      excludeSemantics: true,
      child: Material(
        color: AppUi.card(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.cardRadius),
          side: BorderSide(color: AppUi.border(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Today, ${DateFormat('EEE d MMM').format(now)}',
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: AppUi.textSecondary(context))),
                      const SizedBox(height: 4),
                      Text(
                        main,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: e == null
                              ? AppUi.textSecondary(context)
                              : AppUi.textPrimary(context),
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  ),
                ),
                if (e != null && e.status == WorkStatus.worked)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(_hours(e.hours),
                        style: GoogleFonts.inter(
                            fontSize: 15,
                            color: AppUi.textSecondary(context),
                            fontFeatures: _tabular)),
                  ),
                const SizedBox(width: 8),
                Text(e == null ? 'Log' : 'Edit',
                    style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textPrimary(context))),
                Icon(Icons.chevron_right_rounded,
                    color: AppUi.textSecondary(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The month as a timesheet grid, Monday first. Logged days are filled with
/// their day type's colour; today has an outline.
class _MonthCalendar extends StatelessWidget {
  final DateTime month;
  final Map<int, WorkLogEntry> byDay;
  final Future<void> Function(DateTime, WorkLogEntry?) onTapDay;

  const _MonthCalendar({
    required this.month,
    required this.byDay,
    required this.onTapDay,
  });

  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final lead = DateTime(month.year, month.month, 1).weekday - 1;
    final cells = lead + days;
    final rows = (cells / 7).ceil();
    final dark = AppUi.isDark(context);

    Widget cell(int day) {
      final date = DateTime(month.year, month.month, day);
      final e = byDay[day];
      final isFuture = date.isAfter(today);
      final isToday = date == today;
      final Color fill;
      if (e != null) {
        fill = e.status.color.withValues(alpha: dark ? 0.34 : 0.24);
      } else if (isFuture) {
        fill = Colors.transparent;
      } else {
        fill = AppUi.raised(context);
      }
      final label = e == null
          ? (isFuture ? 'not logged' : 'not logged, tap to log')
          : (e.status == WorkStatus.worked
              ? 'worked ${_hours(e.hours)}'
              : e.status.label);

      return Semantics(
        button: !isFuture,
        label: '${DateFormat('EEEE d MMMM').format(date)}, $label',
        excludeSemantics: true,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: isToday
                ? BorderSide(color: AppUi.textPrimary(context), width: 1.5)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isFuture ? null : () => onTapDay(date, e),
            child: Center(
              child: Text(
                '$day',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                  color: isFuture
                      ? AppUi.textHint(context)
                      : AppUi.textPrimary(context),
                  fontFeatures: _tabular,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(builder: (context, c) {
      final size = (c.maxWidth - _gap * 6) / 7;
      final height = math.min(size, 44.0);
      return Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                SizedBox(
                  width: size,
                  child: ExcludeSemantics(
                    child: Text(
                      const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i],
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                          fontSize: 12, color: AppUi.textHint(context)),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          for (var r = 0; r < rows; r++) ...[
            if (r > 0) const SizedBox(height: _gap),
            Row(
              children: [
                for (var col = 0; col < 7; col++) ...[
                  if (col > 0) const SizedBox(width: _gap),
                  SizedBox(
                    width: size,
                    height: height,
                    child: () {
                      final day = r * 7 + col - lead + 1;
                      if (day < 1 || day > days) return const SizedBox();
                      return cell(day);
                    }(),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    });
  }
}

class _HoursCard extends StatelessWidget {
  final OtnMonthStats stats;
  const _HoursCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('Total worked', _hours(stats.totalHours)),
      ('Overtime', _hours(stats.otHours)),
      ('Average per worked day', _hours(stats.averagePerDay)),
      ('Standard day', '${stats.standardHoursPerDay}h'),
    ];
    return _Card(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardTitle('Hours'),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: AppUi.border(context)),
            _LineRow(label: rows[i].$1, value: rows[i].$2),
          ],
        ],
      ),
    );
  }
}

/// Label on the left, figure on the right, on one ruled line.
class _LineRow extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;

  const _LineRow({
    required this.label,
    required this.value,
    this.strong = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
                color: strong
                    ? AppUi.textPrimary(context)
                    : AppUi.textSecondary(context),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
              color: AppUi.textPrimary(context),
              fontFeatures: _tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// One column per day of the month. The part of a day above the standard
/// day is overtime and takes the accent; the rest stays neutral.
class _DailyHoursChart extends StatelessWidget {
  final int daysInMonth;
  final List<WorkLogEntry> entries;
  final double standard;

  const _DailyHoursChart({
    required this.daysInMonth,
    required this.entries,
    required this.standard,
  });

  @override
  Widget build(BuildContext context) {
    final otDays = entries.where((e) => e.hours > standard).length;
    final longest = entries.fold<double>(0, (m, e) => math.max(m, e.hours));
    return Semantics(
      label: '${entries.length} worked days. Overtime on $otDays of them. '
          'Longest day ${_hours(longest)}.',
      excludeSemantics: true,
      child: SizedBox(
        height: 148,
        width: double.infinity,
        child: CustomPaint(
          painter: _DailyHoursPainter(
            daysInMonth: daysInMonth,
            hoursByDay: {for (final e in entries) e.day: e.hours},
            standard: standard,
            base: AppUi.textHint(context).withValues(alpha: 0.45),
            accent: AppColors.primary,
            line: AppUi.textSecondary(context),
            label: GoogleFonts.inter(
                fontSize: 11,
                color: AppUi.textSecondary(context),
                fontFeatures: _tabular),
          ),
        ),
      ),
    );
  }
}

class _DailyHoursPainter extends CustomPainter {
  final int daysInMonth;
  final Map<int, double> hoursByDay;
  final double standard;
  final Color base;
  final Color accent;
  final Color line;
  final TextStyle label;

  _DailyHoursPainter({
    required this.daysInMonth,
    required this.hoursByDay,
    required this.standard,
    required this.base,
    required this.accent,
    required this.line,
    required this.label,
  });

  TextPainter _text(String s) =>
      TextPainter(
        text: TextSpan(text: s, style: label),
        textDirection: ui.TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const axis = 20.0; // room for the day numbers under the columns
    final chartH = size.height - axis;
    final top = hoursByDay.values.fold<double>(standard, math.max) + 1;
    double y(double h) => chartH - (h / top) * chartH;

    final slot = size.width / daysInMonth;
    final barW = math.max(2.0, slot * 0.6);

    for (final MapEntry(key: day, value: h) in hoursByDay.entries) {
      if (h <= 0) continue;
      final x = (day - 1) * slot + (slot - barW) / 2;
      final normal = math.min(h, standard);
      final r = Radius.circular(math.min(2.0, barW / 2));
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x, y(normal), x + barW, chartH),
          topLeft: h > standard ? Radius.zero : r,
          topRight: h > standard ? Radius.zero : r,
        ),
        Paint()..color = base,
      );
      if (h > standard) {
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x, y(h), x + barW, y(standard)),
            topLeft: r,
            topRight: r,
          ),
          Paint()..color = accent,
        );
      }
    }

    // Standard-day line, dashed, with its value at the right.
    final ly = y(standard);
    final dash = Paint()
      ..color = line.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    final tag = _text('${standard.toStringAsFixed(0)}h');
    final end = size.width - tag.width - 6;
    for (var x = 0.0; x < end; x += 6) {
      canvas.drawLine(Offset(x, ly), Offset(math.min(x + 3, end), ly), dash);
    }
    tag.paint(canvas, Offset(size.width - tag.width, ly - tag.height / 2));

    // Baseline and day numbers.
    canvas.drawLine(Offset(0, chartH), Offset(size.width, chartH),
        Paint()..color = line.withValues(alpha: 0.25));
    for (final d in [1, 8, 15, 22, 29]) {
      if (d > daysInMonth) continue;
      final t = _text('$d');
      final cx = (d - 1) * slot + slot / 2;
      t.paint(canvas, Offset(cx - t.width / 2, chartH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _DailyHoursPainter old) =>
      old.hoursByDay != hoursByDay ||
      old.standard != standard ||
      old.daysInMonth != daysInMonth ||
      old.base != base ||
      old.accent != accent;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Daily Log
// ─────────────────────────────────────────────────────────────────────────────

class _DailyLogTab extends StatelessWidget {
  final OtnMonthStats stats;
  final List<WorkLogEntry> entries;
  final DateTime month;
  final void Function(WorkLogEntry) onEdit;
  final Future<void> Function(WorkLogEntry) onDelete;

  const _DailyLogTab({
    required this.stats,
    required this.entries,
    required this.month,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 80),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_note_rounded,
                  size: 40, color: AppUi.textHint(context)),
              const SizedBox(height: 16),
              Text(
                'No days logged in ${DateFormat('MMMM').format(month)}',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context)),
              ),
              const SizedBox(height: 6),
              Text(
                'Tap + to log a work day, leave or holiday',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 15, color: AppUi.textSecondary(context)),
              ),
            ],
          ),
        ),
      );
    }

    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final byDay = {for (final e in entries) e.day: e};
    final sorted = [...entries]..sort((a, b) => b.day.compareTo(a.day));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardTitle(
                '${stats.workedDays} days worked',
                caption: '${entries.length} of $daysInMonth days logged',
              ),
              const SizedBox(height: 16),
              _MonthStrip(daysInMonth: daysInMonth, byDay: byDay),
            ],
          ),
        ),
        const FormHintText('Tap a day to edit it, or swipe it left to delete',
            padding: EdgeInsets.fromLTRB(4, 16, 4, 8)),
        Container(
          decoration: AppUi.cardDecoration(context),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < sorted.length; i++) ...[
                if (i > 0)
                  Divider(
                      height: 1,
                      thickness: 1,
                      indent: 76,
                      color: AppUi.border(context)),
                _LogRow(
                  entry: sorted[i],
                  standard: stats.standardHoursPerDay.toDouble(),
                  onEdit: () => onEdit(sorted[i]),
                  onDelete: () => onDelete(sorted[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The whole month as one row of thin cells, coloured by day type.
class _MonthStrip extends StatelessWidget {
  final int daysInMonth;
  final Map<int, WorkLogEntry> byDay;
  const _MonthStrip({required this.daysInMonth, required this.byDay});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 24,
        child: Row(
          children: [
            for (var d = 1; d <= daysInMonth; d++) ...[
              if (d > 1) const SizedBox(width: 2),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: byDay[d]?.status.color ?? AppUi.raised(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  final WorkLogEntry entry;
  final double standard;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  const _LogRow({
    required this.entry,
    required this.standard,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final date = DateTime(e.year, e.month, e.day);
    final worked = e.status == WorkStatus.worked;
    final ot = worked ? e.hours - standard : 0.0;

    return Dismissible(
      key: ValueKey(e.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await onDelete();
        return false;
      },
      background: Container(
        color: AppUi.errorText(context),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      child: Semantics(
        button: true,
        label: '${DateFormat('EEEE d MMMM').format(date)}, ${e.status.label}'
            '${worked ? ', ${_hours(e.hours)}' : ''}. Edit',
        excludeSemantics: true,
        child: InkWell(
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Column(
                    children: [
                      Text('${e.day}',
                          style: GoogleFonts.inter(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              color: AppUi.textPrimary(context),
                              fontFeatures: _tabular)),
                      Text(DateFormat('EEE').format(date),
                          style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppUi.textSecondary(context))),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: e.status.color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Text(e.status.label,
                              style: GoogleFonts.inter(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: AppUi.textPrimary(context))),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        worked
                            ? '${_clock(e.inTime)} – ${_clock(e.outTime)}'
                            : 'No working hours',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppUi.textSecondary(context),
                            fontFeatures: _tabular),
                      ),
                    ],
                  ),
                ),
                if (worked)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_hours(e.hours),
                          style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppUi.textPrimary(context),
                              fontFeatures: _tabular)),
                      if (ot > 0)
                        Text('${_hours(ot)} OT',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                color: AppUi.textSecondary(context),
                                fontFeatures: _tabular)),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Payslip
// ─────────────────────────────────────────────────────────────────────────────

class _PayslipTab extends StatelessWidget {
  final OtnMonthStats stats;
  final OtnSettings settings;
  final DateTime month;
  final _Payslip pay;

  const _PayslipTab({
    required this.stats,
    required this.settings,
    required this.month,
    required this.pay,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    final rate = settings.overtimeRatePerHour;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Take-home pay',
                  style: GoogleFonts.inter(
                      fontSize: 15, color: AppUi.textSecondary(context))),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  money(pay.net),
                  maxLines: 1,
                  style: GoogleFonts.inter(
                    fontSize: 36,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    color: AppUi.textPrimary(context),
                    fontFeatures: _tabular,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${DateFormat('MMMM yyyy').format(month)} · '
                '${stats.workedDays} days worked · '
                '${_hours(stats.otHours)} overtime',
                style: GoogleFonts.inter(
                    fontSize: 13, color: AppUi.textSecondary(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _PayCard(
          title: 'Earnings',
          lines: [
            ('Basic salary', pay.basic),
            (
              'Overtime, ${_hours(stats.otHours)} at ${money(rate)} an hour',
              pay.overtime
            ),
            for (final a in settings.allowances)
              ('${a.name}${a.epfEligible ? ' (EPF)' : ''}', a.amount),
          ],
          totalLabel: 'Gross pay',
          total: pay.gross,
          money: money,
        ),
        const SizedBox(height: 12),
        _PayCard(
          title: 'Deductions',
          lines: [
            if (pay.processing > 0) ('Processing', pay.processing),
            ('EPF, ${settings.epfRate.toStringAsFixed(0)}% of base', pay.epf),
            ('ETF, ${settings.etfRate.toStringAsFixed(0)}% of base', pay.etf),
            for (final d in settings.deductions) (d.name, d.amount),
          ],
          totalLabel: 'Total deductions',
          total: pay.deductions,
          money: money,
        ),
        const SizedBox(height: 12),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: _LineRow(
            label: 'Take-home pay',
            value: money(pay.net),
            strong: true,
          ),
        ),
        const FormHintText(
          'Worked out from the salary, rates and allowances in Setup. '
          'Your real payslip may differ.',
          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
        ),
      ],
    );
  }
}

class _PayCard extends StatelessWidget {
  final String title;
  final List<(String, double)> lines;
  final String totalLabel;
  final double total;
  final String Function(double) money;

  const _PayCard({
    required this.title,
    required this.lines,
    required this.totalLabel,
    required this.total,
    required this.money,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(title),
          const SizedBox(height: 4),
          for (final l in lines) _LineRow(label: l.$1, value: money(l.$2)),
          Divider(height: 1, thickness: 1, color: AppUi.border(context)),
          _LineRow(label: totalLabel, value: money(total), strong: true),
        ],
      ),
    );
  }
}
