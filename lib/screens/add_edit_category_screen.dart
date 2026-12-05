import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../models/category_model.dart';
import '../providers/category_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// New or edited category on one screen: a live preview of the badge, the
/// name, expense or income, an icon (with suggestions that follow the name)
/// and a colour. Pops with the saved [AppCategory].
class AddEditCategoryScreen extends StatefulWidget {
  final CategoryType initialType;
  final AppCategory? editCategory;

  /// Prefills the name, e.g. from a search that found nothing.
  final String? initialName;

  const AddEditCategoryScreen({
    super.key,
    required this.initialType,
    this.editCategory,
    this.initialName,
  });

  @override
  State<AddEditCategoryScreen> createState() => _AddEditCategoryScreenState();
}

/// Words in a category name that point to an icon.
const Map<String, IconData> _iconWords = {
  'food': Icons.restaurant_rounded,
  'eat': Icons.restaurant_rounded,
  'lunch': Icons.restaurant_rounded,
  'dinner': Icons.restaurant_rounded,
  'restaurant': Icons.restaurant_rounded,
  'grocer': Icons.shopping_cart_rounded,
  'supermarket': Icons.shopping_cart_rounded,
  'shop': Icons.shopping_bag_rounded,
  'cloth': Icons.shopping_bag_rounded,
  'car': Icons.directions_car_rounded,
  'transport': Icons.directions_car_rounded,
  'taxi': Icons.directions_car_rounded,
  'uber': Icons.directions_car_rounded,
  'bus': Icons.directions_car_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'petrol': Icons.local_gas_station_rounded,
  'gas': Icons.local_gas_station_rounded,
  'home': Icons.home_rounded,
  'house': Icons.home_rounded,
  'rent': Icons.home_rounded,
  'bill': Icons.receipt_long_rounded,
  'utilit': Icons.receipt_long_rounded,
  'electric': Icons.receipt_long_rounded,
  'water': Icons.receipt_long_rounded,
  'phone': Icons.receipt_long_rounded,
  'health': Icons.medical_services_rounded,
  'medic': Icons.medical_services_rounded,
  'doctor': Icons.medical_services_rounded,
  'pharma': Icons.medical_services_rounded,
  'gym': Icons.fitness_center_rounded,
  'fitness': Icons.fitness_center_rounded,
  'sport': Icons.fitness_center_rounded,
  'school': Icons.school_rounded,
  'educat': Icons.school_rounded,
  'class': Icons.school_rounded,
  'tuition': Icons.school_rounded,
  'book': Icons.school_rounded,
  'travel': Icons.flight_rounded,
  'trip': Icons.flight_rounded,
  'holiday': Icons.flight_rounded,
  'flight': Icons.flight_rounded,
  'music': Icons.music_note_rounded,
  'spotify': Icons.headphones_rounded,
  'subscri': Icons.headphones_rounded,
  'game': Icons.sports_esports_rounded,
  'movie': Icons.movie_rounded,
  'film': Icons.movie_rounded,
  'netflix': Icons.movie_rounded,
  'entertain': Icons.movie_rounded,
  'pet': Icons.pets_rounded,
  'dog': Icons.pets_rounded,
  'cat': Icons.pets_rounded,
  'gift': Icons.card_giftcard_rounded,
  'present': Icons.card_giftcard_rounded,
  'love': Icons.favorite_rounded,
  'date': Icons.favorite_rounded,
  'kid': Icons.child_care_rounded,
  'child': Icons.child_care_rounded,
  'baby': Icons.child_care_rounded,
  'garden': Icons.eco_rounded,
  'plant': Icons.eco_rounded,
  'salary': Icons.monetization_on_rounded,
  'wage': Icons.monetization_on_rounded,
  'pay': Icons.monetization_on_rounded,
  'bonus': Icons.star_rounded,
  'business': Icons.business_center_rounded,
  'work': Icons.business_center_rounded,
  'freelanc': Icons.laptop_rounded,
  'laptop': Icons.laptop_rounded,
  'tech': Icons.laptop_rounded,
  'invest': Icons.trending_up_rounded,
  'stock': Icons.trending_up_rounded,
  'dividend': Icons.trending_up_rounded,
  'saving': Icons.savings_rounded,
  'interest': Icons.savings_rounded,
  'exchange': Icons.currency_exchange_rounded,
  'forex': Icons.currency_exchange_rounded,
  'cash': Icons.attach_money_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
};

class _AddEditCategoryScreenState extends State<AddEditCategoryScreen> {
  final _nameCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _nameFocus = FocusNode();

  late CategoryType _type;
  late IconData _icon;
  late Color _color;
  bool _iconPicked = false;
  bool _saving = false;
  bool _triedSave = false;

  bool get _isEditing => widget.editCategory != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editCategory;
    _type = e?.type ?? widget.initialType;
    _icon = e?.icon ?? Icons.more_horiz_rounded;
    _color = e?.color ?? AppCategory.availableColors.first;
    _iconPicked = e != null;
    _nameCtrl.text = e?.name ?? widget.initialName ?? '';
    _noteCtrl.text = e?.note ?? '';
    if (!_isEditing && _nameCtrl.text.isNotEmpty) _suggestIcon();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _noteCtrl.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  String get _name => _nameCtrl.text.trim();

  /// Icons whose keyword appears in the name, best first, no repeats.
  List<IconData> get _suggested {
    final n = _name.toLowerCase();
    if (n.isEmpty) return const [];
    final out = <IconData>[];
    for (final entry in _iconWords.entries) {
      if (n.contains(entry.key) && !out.contains(entry.value)) {
        out.add(entry.value);
      }
    }
    return out.take(5).toList();
  }

  /// Until the person picks an icon themselves, follow the name.
  void _suggestIcon() {
    if (_iconPicked) return;
    final s = _suggested;
    _icon = s.isNotEmpty ? s.first : Icons.more_horiz_rounded;
  }

  String? get _nameError {
    if (_name.isEmpty) {
      return _triedSave ? 'Give the category a name.' : null;
    }
    final clash = context.read<CategoryProvider>().categoriesForType(_type).any(
        (c) =>
            c.name.toLowerCase() == _name.toLowerCase() &&
            !(_isEditing &&
                c.name == widget.editCategory!.name &&
                c.type == widget.editCategory!.type));
    if (!clash) return null;
    final kind = _type == CategoryType.expense ? 'an expense' : 'an income';
    return 'You already have $kind category called "$_name".';
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _triedSave = true);
    if (_name.isEmpty || _nameError != null) {
      _nameFocus.requestFocus();
      return;
    }
    setState(() => _saving = true);

    final provider = context.read<CategoryProvider>();
    final note = _noteCtrl.text.trim();
    final e = widget.editCategory;
    final saved = AppCategory(
      id: e?.id,
      name: _name,
      icon: _icon,
      color: _color,
      type: _type,
      isDefault: e?.isDefault ?? false,
      parentCategory: e?.parentCategory,
      subcategories: e?.subcategories ?? const [],
      monthlyBudget: e?.monthlyBudget,
      note: note.isEmpty ? null : note,
      includeInReports: e?.includeInReports ?? true,
      showOnDashboard: e?.showOnDashboard ?? true,
      isActive: e?.isActive ?? true,
      usageCount: e?.usageCount ?? 0,
    );

    if (e != null) {
      provider.updateCategory(e, saved);
    } else {
      provider.addCategory(saved);
    }
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final nameError = _nameError;
    final suggested = _suggested;
    final others =
        AppCategory.availableIcons.where((i) => !suggested.contains(i));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IconButton(
            tooltip: 'Back',
            style: AppUi.roundIconStyle(context),
            icon: const Icon(Icons.chevron_left_rounded, size: 22),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: Text(
          _isEditing ? 'Edit Category' : 'New Category',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          // ── Preview + name ──────────────────────────────────────────────
          Center(
            child: _BadgePreview(icon: _icon, color: _color),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            focusNode: _nameFocus,
            autofocus: !_isEditing && _nameCtrl.text.isEmpty,
            textAlign: TextAlign.center,
            maxLength: 30,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(_suggestIcon),
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            style: GoogleFonts.inter(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppUi.textPrimary(context),
            ),
            decoration: bareInput(
              counterText: '',
              hintText: 'Category name',
              hintStyle: GoogleFonts.inter(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppUi.textHint(context),
              ),
            ),
          ),
          if (nameError != null)
            Center(
              child: FormErrorText(
                nameError,
                padding: const EdgeInsets.only(top: 8),
              ),
            ),
          const SizedBox(height: 24),

          // ── Type ────────────────────────────────────────────────────────
          if (_isEditing && widget.editCategory!.isDefault)
            FormHintText(
              _type == CategoryType.expense
                  ? 'A built-in expense category.'
                  : 'A built-in income category.',
              padding: const EdgeInsets.symmetric(horizontal: 4),
            )
          else
            FormSegmented<CategoryType>(
              options: const [
                (CategoryType.expense, 'Expense'),
                (CategoryType.income, 'Income'),
              ],
              selected: _type,
              onChanged: (t) => setState(() => _type = t),
            ),

          // ── Icons ───────────────────────────────────────────────────────
          if (suggested.isNotEmpty) ...[
            const SectionHeader(
              'Suggested icons',
              padding: EdgeInsets.fromLTRB(4, 28, 4, 12),
            ),
            _IconGrid(
              icons: suggested,
              selected: _icon,
              color: _color,
              onPick: _pickIcon,
            ),
          ],
          SectionHeader(
            suggested.isEmpty ? 'Icon' : 'All icons',
            padding: const EdgeInsets.fromLTRB(4, 28, 4, 12),
          ),
          _IconGrid(
            icons: others.toList(),
            selected: _icon,
            color: _color,
            onPick: _pickIcon,
          ),

          // ── Colour ──────────────────────────────────────────────────────
          const SectionHeader(
            'Colour',
            padding: EdgeInsets.fromLTRB(4, 28, 4, 12),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var i = 0; i < AppCategory.availableColors.length; i++)
                _ColourDot(
                  color: AppCategory.availableColors[i],
                  label: _colourNames[i],
                  selected: AppCategory.availableColors[i].toARGB32() ==
                      _color.toARGB32(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _color = AppCategory.availableColors[i]);
                  },
                ),
            ],
          ),

          // ── Note ────────────────────────────────────────────────────────
          const SizedBox(height: 28),
          Container(
            decoration: AppUi.cardDecoration(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                const FormRowIcon(Icons.notes_rounded),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _noteCtrl,
                    maxLength: 120,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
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
          ),
        ],
      ),
      bottomNavigationBar: FormSaveButton(
        label: _isEditing ? 'Save Changes' : 'Create Category',
        enabled: _name.isNotEmpty && nameError == null,
        busy: _saving,
        onPressed: _save,
      ),
    );
  }

  void _pickIcon(IconData icon) {
    HapticFeedback.selectionClick();
    setState(() {
      _icon = icon;
      _iconPicked = true;
    });
  }
}

const List<String> _colourNames = [
  'Purple',
  'Blue',
  'Teal',
  'Cyan',
  'Amber',
  'Orange',
  'Pink',
  'Grey',
];

// ── Pieces ──────────────────────────────────────────────────────────────────

class _BadgePreview extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _BadgePreview({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        width: 88,
        height: 88,
        decoration: BoxDecoration(
          color: color.withValues(alpha: AppUi.isDark(context) ? 0.22 : 0.16),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Icon(icon, color: color, size: 44),
      ),
    );
  }
}

class _IconGrid extends StatelessWidget {
  final List<IconData> icons;
  final IconData selected;
  final Color color;
  final ValueChanged<IconData> onPick;

  const _IconGrid({
    required this.icons,
    required this.selected,
    required this.color,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // As many 52pt circles as fit, at least 12pt apart.
      final perRow = ((c.maxWidth + 12) / (52 + 12)).floor().clamp(4, 8);
      final size = (c.maxWidth - 12 * (perRow - 1)) / perRow;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final icon in icons)
            _IconChoice(
              icon: icon,
              size: size,
              color: color,
              selected: icon == selected,
              onTap: () => onPick(icon),
            ),
        ],
      );
    });
  }
}

class _IconChoice extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _IconChoice({
    required this.icon,
    required this.size,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Icon',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected
                ? color.withValues(alpha: AppUi.isDark(context) ? 0.22 : 0.16)
                : AppUi.raised(context),
            border: Border.all(
              color: selected ? color : Colors.transparent,
              width: 2,
            ),
          ),
          child: Icon(
            icon,
            size: 24,
            color: selected ? color : AppUi.textSecondary(context),
          ),
        ),
      ),
    );
  }
}

class _ColourDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ColourDot({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppUi.textPrimary(context) : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: selected
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                : null,
          ),
        ),
      ),
    );
  }
}
