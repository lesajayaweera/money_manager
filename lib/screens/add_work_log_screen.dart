import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/otn_models.dart';
import '../providers/otn_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// Bottom sheet that logs one day for the OT tracker: worked (with hours and
/// in / out times), leave, no pay or a holiday.
///
/// Problems are shown inline as soon as they appear (a day that is already
/// logged, a future date, more than 24 hours) and Save stays disabled until
/// the day is valid, so nothing fails silently behind the sheet.
class AddWorkLogScreen extends StatefulWidget {
  final WorkLogEntry? existing;

  /// Day a new entry starts on. Defaults to today.
  final DateTime? initialMonth;

  const AddWorkLogScreen({super.key, this.existing, this.initialMonth});

  @override
  State<AddWorkLogScreen> createState() => _AddWorkLogScreenState();
}

class _AddWorkLogScreenState extends State<AddWorkLogScreen> {
  final _hoursController = TextEditingController();
  final _hoursFocus = FocusNode();

  /// The entry being edited. Changes when the user jumps to an existing day.
  WorkLogEntry? _existing;
  late DateTime _date;
  TimeOfDay? _inTime;
  TimeOfDay? _outTime;
  late WorkStatus _status;
  bool _isSaving = false;

  bool get _isWorked => _status == WorkStatus.worked;
  bool get _isEditing => _existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _load(e);
    } else {
      final start = widget.initialMonth ?? DateTime.now();
      _date = DateTime(start.year, start.month, start.day);
      _status = WorkStatus.worked;
      final standard =
          context.read<OtnProvider>().settings.standardHoursPerDay;
      _hoursController.text = _plain(standard);
    }
    _hoursController.addListener(_refresh);
  }

  void _load(WorkLogEntry e) {
    _existing = e;
    _date = DateTime(e.year, e.month, e.day);
    _inTime = e.inTime != null ? _parseTime(e.inTime!) : null;
    _outTime = e.outTime != null ? _parseTime(e.outTime!) : null;
    _status = e.status;
    _hoursController.text = e.status == WorkStatus.worked ? _plain(e.hours) : '';
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _hoursController.dispose();
    _hoursFocus.dispose();
    super.dispose();
  }

  // ── Values ─────────────────────────────────────────────────────────────────

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  static String _h(double v) => '${_plain(v)}h';

  static TimeOfDay? _parseTime(String t) {
    final parts = t.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  static String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static double _between(TimeOfDay a, TimeOfDay b) {
    var diff = (b.hour * 60 + b.minute) - (a.hour * 60 + a.minute);
    if (diff < 0) diff += 24 * 60; // crosses midnight
    return diff / 60.0;
  }

  double get _hours => double.tryParse(_hoursController.text.trim()) ?? 0;

  WorkLogEntry? _clash(OtnProvider p) {
    for (final e in p.entries) {
      if (e.year == _date.year &&
          e.month == _date.month &&
          e.day == _date.day &&
          e.id != _existing?.id) {
        return e;
      }
    }
    return null;
  }

  bool get _isFuture {
    final now = DateTime.now();
    return _date.isAfter(DateTime(now.year, now.month, now.day));
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = DateTime(2020);
    final initial =
        _date.isAfter(today) ? today : (_date.isBefore(first) ? first : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool isIn}) async {
    FocusScope.of(context).unfocus();
    final current = isIn ? _inTime : _outTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: current ??
          (isIn
              ? const TimeOfDay(hour: 8, minute: 0)
              : const TimeOfDay(hour: 17, minute: 0)),
    );
    if (picked == null) return;
    setState(() {
      if (isIn) {
        _inTime = picked;
      } else {
        _outTime = picked;
      }
      // Fill in the hours once both times are known.
      if (_inTime != null && _outTime != null) {
        _hoursController.text = _plain(_between(_inTime!, _outTime!));
      }
    });
  }

  void _setStatus(WorkStatus s) {
    setState(() {
      _status = s;
      if (s == WorkStatus.worked && _hours <= 0) {
        final standard =
            context.read<OtnProvider>().settings.standardHoursPerDay;
        _hoursController.text = _plain(standard);
      }
    });
  }

  Future<void> _save() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    final provider = context.read<OtnProvider>();
    final entry = WorkLogEntry(
      id: _existing?.id ?? const Uuid().v4(),
      year: _date.year,
      month: _date.month,
      day: _date.day,
      inTime: _isWorked && _inTime != null ? _fmt(_inTime!) : null,
      outTime: _isWorked && _outTime != null ? _fmt(_outTime!) : null,
      hours: _isWorked ? _hours : 0,
      status: _status,
    );
    try {
      if (_isEditing) {
        await provider.updateEntry(entry);
      } else {
        await provider.addEntry(entry);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSheetError("Couldn't save this day. $e");
    }
  }

  Future<void> _delete() async {
    final e = _existing;
    if (e == null) return;
    final day = DateFormat('EEE d MMM').format(_date);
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
          'The ${e.status.label.toLowerCase()} entry for this day will be '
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
    if (confirmed != true || !mounted) return;
    await context.read<OtnProvider>().deleteEntry(e.id);
    if (mounted) Navigator.of(context).pop();
  }

  /// Errors from saving are shown inside the sheet, where they can be seen.
  String? _saveError;
  void _showSheetError(String msg) => setState(() => _saveError = msg);

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OtnProvider>();
    final standard = provider.settings.standardHoursPerDay;
    final clash = _clash(provider);
    final hours = _hours;
    final tooLong = _isWorked && hours > 24;
    final canSave = clash == null &&
        !_isFuture &&
        (!_isWorked || (hours > 0 && !tooLong));
    final divider =
        Divider(height: 1, thickness: 1, color: AppUi.border(context));

    String caption;
    if (!_isWorked) {
      caption = 'No working hours on a ${_status.label.toLowerCase()} day';
    } else {
      final times = (_inTime != null && _outTime != null)
          ? '${_inTime!.format(context)} to ${_outTime!.format(context)} · '
          : '';
      final String extra;
      if (hours <= 0) {
        extra = 'How many hours did you work?';
      } else if (hours > standard) {
        extra = '${_h(hours - standard)} overtime';
      } else if (hours == standard) {
        extra = 'A standard ${_h(standard)} day';
      } else {
        extra = '${_h(standard - hours)} under a ${_h(standard)} day';
      }
      caption = '$times$extra';
    }

    return Container(
      decoration: BoxDecoration(
        color: AppUi.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppUi.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit Day' : 'Log a Day',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: Icon(Icons.close_rounded,
                        color: AppUi.textSecondary(context)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: FormSegmented<WorkStatus>(
                      options: [
                        for (final s in WorkStatus.values) (s, s.label),
                      ],
                      selected: _status,
                      onChanged: _setStatus,
                    ),
                  ),
                  _HoursHero(
                    controller: _hoursController,
                    focusNode: _hoursFocus,
                    enabled: _isWorked,
                    caption: caption,
                  ),
                  if (tooLong)
                    const FormErrorText(
                        'A day has 24 hours. Lower the hours to save.'),
                  divider,
                  FormPickerRow(
                    leading: Icons.calendar_today_rounded,
                    label: 'Date',
                    value: DateFormat('EEE, d MMMM yyyy').format(_date),
                    onTap: _pickDate,
                  ),
                  if (clash != null)
                    _ClashNote(
                      date: _date,
                      clash: clash,
                      onEdit: () => setState(() => _load(clash)),
                    )
                  else if (_isFuture)
                    const FormErrorText(
                        "This day hasn't happened yet. Pick today or an "
                        'earlier day.'),
                  if (_isWorked) ...[
                    divider,
                    FormPickerRow(
                      leading: Icons.login_rounded,
                      label: 'In',
                      value: _inTime?.format(context) ?? 'Not set',
                      muted: _inTime == null,
                      onTap: () => _pickTime(isIn: true),
                    ),
                    divider,
                    FormPickerRow(
                      leading: Icons.logout_rounded,
                      label: 'Out',
                      value: _outTime?.format(context) ?? 'Not set',
                      muted: _outTime == null,
                      onTap: () => _pickTime(isIn: false),
                    ),
                    const FormHintText(
                        'Optional. With both times set, the hours are worked '
                        'out for you.',
                        padding: EdgeInsets.fromLTRB(20, 0, 20, 16)),
                  ],
                  if (_isEditing) ...[
                    divider,
                    _DeleteRow(onTap: _delete),
                  ],
                  divider,
                  if (_saveError != null)
                    FormErrorText(_saveError!,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0)),
                ],
              ),
            ),
            FormSaveButton(
              label: _isEditing ? 'Save Changes' : 'Save Day',
              enabled: canSave,
              busy: _isSaving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pieces ──────────────────────────────────────────────────────────────────

class _HoursHero extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final String caption;

  const _HoursHero({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final big = GoogleFonts.inter(
      fontSize: 56,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.5,
      color: AppUi.textPrimary(context),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final hint = big.copyWith(color: AppUi.textHint(context));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? focusNode.requestFocus : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: Column(
          children: [
            if (enabled)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: IntrinsicWidth(
                      child: Semantics(
                        label: 'Hours worked',
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          style: big,
                          textAlign: TextAlign.end,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'^\d{0,2}\.?\d{0,2}')),
                          ],
                          decoration: bareInput(hintText: '0', hintStyle: hint),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ExcludeSemantics(child: Text('h', style: hint)),
                ],
              ),
            if (enabled) const SizedBox(height: 8),
            Text(
              caption,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 15, color: AppUi.textSecondary(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the chosen date already has an entry, with a way to edit that
/// one instead of making a second.
class _ClashNote extends StatelessWidget {
  final DateTime date;
  final WorkLogEntry clash;
  final VoidCallback onEdit;

  const _ClashNote({
    required this.date,
    required this.clash,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final day = DateFormat('EEE d MMM').format(date);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: FormErrorText(
              '$day is already logged as ${clash.status.label.toLowerCase()}',
              padding: EdgeInsets.zero,
            ),
          ),
          TextButton(
            onPressed: onEdit,
            child: Text('Edit That Day',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context))),
          ),
        ],
      ),
    );
  }
}

class _DeleteRow extends StatelessWidget {
  final VoidCallback onTap;
  const _DeleteRow({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = AppUi.errorText(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppUi.raised(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.delete_outline_rounded, color: color),
              ),
              const SizedBox(width: 16),
              Text('Delete Day',
                  style: GoogleFonts.inter(fontSize: 16, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
