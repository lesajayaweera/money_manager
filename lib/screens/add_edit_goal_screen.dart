import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../core/constants/app_colors.dart';
import '../models/goal_model.dart';
import '../providers/goal_provider.dart';
import '../providers/wallet_provider.dart';
import '../models/wallet_model.dart';
import '../widgets/ui_kit.dart';

class AddEditGoalScreen extends StatefulWidget {
  final GoalModel? editGoal;

  const AddEditGoalScreen({super.key, this.editGoal});

  @override
  State<AddEditGoalScreen> createState() => _AddEditGoalScreenState();
}

class _AddEditGoalScreenState extends State<AddEditGoalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _targetController = TextEditingController();
  final _savedController = TextEditingController();
  final _noteController = TextEditingController();

  DateTime _targetDate = DateTime.now().add(const Duration(days: 180));
  String _selectedCategory = GoalCategory.all.first.name;
  String? _selectedWalletName;
  bool _isSaving = false;

  bool get _isEditing => widget.editGoal != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final g = widget.editGoal!;
      _nameController.text = g.name;
      _targetController.text = g.targetAmount.toStringAsFixed(0);
      _savedController.text = g.savedAmount.toStringAsFixed(0);
      _noteController.text = g.note ?? '';
      _targetDate = g.targetDate;
      _selectedCategory = g.categoryName;
      _selectedWalletName = g.walletName;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _savedController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate,
      firstDate: DateTime.now(),
      lastDate: DateTime(2040),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _targetDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final target = double.tryParse(_targetController.text.trim());
    final saved = double.tryParse(_savedController.text.trim()) ?? 0.0;

    if (target == null || target <= 0) {
      _showSnack('Enter a valid target amount');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final provider = context.read<GoalProvider>();
      final goal = GoalModel(
        id: widget.editGoal?.id,
        name: _nameController.text.trim(),
        targetAmount: target,
        savedAmount: saved,
        targetDate: _targetDate,
        categoryName: _selectedCategory,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        createdAt: widget.editGoal?.createdAt ?? DateTime.now(),
        walletName: _selectedWalletName,
      );

      if (_isEditing) {
        await provider.updateGoal(goal);
      } else {
        await provider.addGoal(goal);
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        _showSnack('Error: ${e.toString()}');
        setState(() => _isSaving = false);
      }
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg,
            style: GoogleFonts.inter(fontSize: 14, color: Colors.white)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.expense,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          style: AppUi.roundIconStyle(context),
          icon: Icon(Icons.chevron_left_rounded,
              color: Theme.of(context).textTheme.titleLarge?.color ??
                  Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _isEditing ? 'Edit Goal' : 'Add Goal',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color:
                Theme.of(context).textTheme.titleLarge?.color ?? Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Goal Name
              const _FormLabel('Goal Name'),
              const SizedBox(height: 8),
              _TextInput(
                controller: _nameController,
                hint: 'e.g. New Laptop',
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter goal name' : null,
              ),
              const SizedBox(height: 20),

              // Target Amount
              const _FormLabel('Target Amount (Rs.)'),
              const SizedBox(height: 8),
              _NumberInput(
                controller: _targetController,
                hint: '120,000',
              ),
              const SizedBox(height: 20),

              // Saved Amount
              const _FormLabel('Saved Amount (Rs.)'),
              const SizedBox(height: 8),
              _NumberInput(
                controller: _savedController,
                hint: '0',
                required: false,
              ),
              const SizedBox(height: 20),

              // Target Date
              const _FormLabel('Target Date'),
              const SizedBox(height: 8),
              _DateField(date: _targetDate, onTap: _pickDate),
              const SizedBox(height: 20),

              // Icon / Category
              const _FormLabel('Icon / Category'),
              const SizedBox(height: 8),
              _CategoryDropdown(
                selected: _selectedCategory,
                onChanged: (val) => setState(() => _selectedCategory = val!),
              ),
              const SizedBox(height: 20),

              // Account Type (Wallet)
              const _FormLabel('Account Type'),
              const SizedBox(height: 8),
              _WalletDropdown(
                selected: _selectedWalletName,
                onChanged: (val) => setState(() => _selectedWalletName = val),
              ),
              const SizedBox(height: 20),

              // Note
              const _FormLabel('Note (Optional)'),
              const SizedBox(height: 8),
              _NoteInput(
                controller: _noteController,
                hint: 'e.g. Save for a new work laptop.',
              ),
              const SizedBox(height: 36),

              // Save button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    disabledBackgroundColor: AppColors.primary.withOpacity(0.6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _isEditing ? 'Update Goal' : 'Save Goal',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Helper Widgets ───────────────────────────────────────────────────────────

class _FormLabel extends StatelessWidget {
  final String text;
  const _FormLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: Theme.of(context).textTheme.titleLarge?.color ?? Colors.white,
      ),
    );
  }
}

InputDecoration _inputDecoration(BuildContext context, String hint) =>
    InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
          color: Theme.of(context).textTheme.bodySmall?.color ?? Colors.white,
          fontSize: 15),
      filled: true,
      fillColor: Theme.of(context).colorScheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Theme.of(context).dividerColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Theme.of(context).dividerColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.expense),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.expense, width: 1.5),
      ),
    );

class _TextInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final String? Function(String?)? validator;

  const _TextInput(
      {required this.controller, required this.hint, this.validator});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      style: GoogleFonts.inter(
          fontSize: 15,
          color: Theme.of(context).textTheme.titleLarge?.color ?? Colors.white),
      decoration: _inputDecoration(context, hint),
      validator: validator,
    );
  }
}

class _NumberInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool required;

  const _NumberInput(
      {required this.controller, required this.hint, this.required = true});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: GoogleFonts.inter(
          fontSize: 15,
          color: Theme.of(context).textTheme.titleLarge?.color ?? Colors.white),
      decoration: _inputDecoration(context, hint),
      validator: required
          ? (v) => (v == null || v.trim().isEmpty) ? 'Enter an amount' : null
          : null,
    );
  }
}

class _NoteInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;

  const _NoteInput({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLines: 4,
      style: GoogleFonts.inter(
          fontSize: 15,
          color: Theme.of(context).textTheme.titleLarge?.color ?? Colors.white),
      decoration: _inputDecoration(context, hint),
    );
  }
}

class _DateField extends StatelessWidget {
  final DateTime date;
  final VoidCallback onTap;

  const _DateField({required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_month_outlined,
                color: Theme.of(context).textTheme.bodyMedium?.color ??
                    Colors.white,
                size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                DateFormat('d MMM yyyy').format(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                    fontSize: 15,
                    color: Theme.of(context).textTheme.titleLarge?.color ??
                        Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryDropdown extends StatelessWidget {
  final String selected;
  final ValueChanged<String?> onChanged;

  const _CategoryDropdown({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected,
          isExpanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: Theme.of(context).textTheme.bodyMedium?.color ??
                  Colors.white),
          dropdownColor: Theme.of(context).colorScheme.surface,
          selectedItemBuilder: (_) => GoalCategory.all
              .map((c) => _CatRow(cat: c, isSelected: true))
              .toList(),
          items: GoalCategory.all
              .map((c) => DropdownMenuItem<String>(
                    value: c.name,
                    child: _CatRow(cat: c, isSelected: false),
                  ))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _CatRow extends StatelessWidget {
  final GoalCategory cat;
  final bool isSelected;
  const _CatRow({required this.cat, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration:
              BoxDecoration(color: cat.lightColor, shape: BoxShape.circle),
          child: Icon(cat.icon, color: cat.color, size: 17),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            cat.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
              color:
                  Theme.of(context).textTheme.titleLarge?.color ?? Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Wallet Dropdown ──────────────────────────────────────────────────────────

class _WalletDropdown extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;

  const _WalletDropdown({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final wallets = context.watch<WalletProvider>().wallets;
    final effectiveSelected =
        (selected != null && wallets.any((w) => w.name == selected))
            ? selected
            : null;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: effectiveSelected,
          isExpanded: true,
          hint: Text(
            'Select wallet (optional)',
            style: GoogleFonts.inter(
                color: Theme.of(context).textTheme.bodySmall?.color ??
                    Colors.white,
                fontSize: 15),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: Theme.of(context).textTheme.bodyMedium?.color ??
                  Colors.white),
          dropdownColor: Theme.of(context).colorScheme.surface,
          items: [
            DropdownMenuItem<String>(
              value: null,
              child: Text(
                'None',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    color: Theme.of(context).textTheme.bodyMedium?.color ??
                        Colors.white),
              ),
            ),
            ...wallets.map((w) => DropdownMenuItem<String>(
                  value: w.name,
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color(w.colorValue).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          WalletIconHelper.fromCodePoint(w.iconCodePoint),
                          color: Color(w.colorValue),
                          size: 17,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          w.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            color:
                                Theme.of(context).textTheme.titleLarge?.color ??
                                    Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
