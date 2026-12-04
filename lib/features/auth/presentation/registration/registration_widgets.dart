import 'package:flutter/material.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/icons.dart';
import '../../data/models.dart';

bool _still(BuildContext context) => context.reduceMotion;

Duration _dur(BuildContext context, [int ms = 220]) => _still(context) ? Duration.zero : Duration(milliseconds: ms);

// ---------------------------------------------------------------------------
// Labeled steps
// ---------------------------------------------------------------------------

/// "Account - Campus - Profile": numbered circles joined by a line, each with its label underneath.
/// Done steps show a check, the current one is ringed, the rest are quiet. Only a few labels are used (one per
/// phase, not one per screen), so it fits on a 320px phone and stays calm on the website.
class WizardStepper extends StatelessWidget {
  const WizardStepper({super.key, required this.labels, required this.current});

  final List<String> labels;
  final int current;

  static const double _node = 30;
  static const double _labelWidth = 76;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final last = labels.length - 1;
    return Semantics(
      container: true,
      label: 'Step ${current + 1} of ${labels.length}: ${labels[current.clamp(0, last)]}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            SizedBox(
              width: _labelWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Node(index: i, current: current),
                  const SizedBox(height: 6),
                  AnimatedDefaultTextStyle(
                    duration: _dur(context),
                    style: (t.labelMedium ?? const TextStyle()).copyWith(
                      color: i <= current ? p.ink : p.muted,
                      fontWeight: i == current ? AppType.heavy : AppType.strong,
                    ),
                    child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
            if (i < last)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: _node / 2 - 1),
                  child: AnimatedContainer(
                    duration: _dur(context, 300),
                    height: 2,
                    decoration: BoxDecoration(color: i < current ? p.accent : p.border, borderRadius: BorderRadius.circular(1)),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({required this.index, required this.current});

  final int index;
  final int current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = index < current;
    final active = index == current;
    return AnimatedContainer(
      duration: _dur(context, 250),
      width: WizardStepper._node,
      height: WizardStepper._node,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? p.accent : (active ? p.accent.withAlpha(28) : p.surface),
        border: Border.all(color: done || active ? p.accent : p.border, width: active ? 2 : 1.5),
      ),
      child: done
          ? AppIcon(AppIcons.check, size: 16, color: p.onAccent, strokeWidth: 2.8)
          : Text('${index + 1}', style: context.text.labelMedium?.copyWith(color: active ? p.accent : p.muted, fontWeight: AppType.heavy, height: 1)),
    );
  }
}

// ---------------------------------------------------------------------------
// Buyer or seller
// ---------------------------------------------------------------------------

/// Two large cards: "I want to buy" and "I want to sell". Side by side when there is room, stacked on very
/// narrow phones. The error text sits underneath when nothing is chosen.
class RolePicker extends StatelessWidget {
  const RolePicker({super.key, required this.value, required this.onChanged, this.errorText});

  final AppRole? value;
  final ValueChanged<AppRole> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final buy = _RoleCard(
      icon: AppIcons.bag,
      title: 'I want to buy',
      body: 'Browse listings, message sellers and save favourites.',
      selected: value == AppRole.buyer,
      onTap: () => onChanged(AppRole.buyer),
    );
    final sell = _RoleCard(
      icon: AppIcons.store,
      title: 'I want to sell',
      body: 'Post products and services. Your first ${AppConfig.freeListingLimit} listings are free.',
      selected: value == AppRole.seller,
      onTap: () => onChanged(AppRole.seller),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('How will you use UNI-SHOP?', style: t.titleMedium),
        const SizedBox(height: 2),
        Text('You can start selling later from your profile.', style: t.bodySmall?.copyWith(color: p.muted)),
        const SizedBox(height: Space.md),
        LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 340) {
            return Column(children: [buy, const SizedBox(height: Space.md), sell]);
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Expanded(child: buy), const SizedBox(width: Space.md), Expanded(child: sell)],
            ),
          );
        }),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(errorText!, style: t.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.icon, required this.title, required this.body, required this.selected, required this.onTap});

  final String icon;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $body',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rLg,
        onTap: () {
          Haptic.toggle();
          onTap();
        },
        child: AnimatedContainer(
          duration: _dur(context),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            borderRadius: Radii.rLg,
            color: selected ? p.primary.withAlpha(14) : p.surface,
            border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AnimatedContainer(
                    duration: _dur(context),
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? p.primary : p.surfaceAlt),
                    child: AppIcon(icon, size: 24, color: selected ? p.onPrimary : p.muted),
                  ),
                  AnimatedScale(
                    duration: _dur(context),
                    scale: selected ? 1 : 0,
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.primary),
                      child: AppIcon(AppIcons.check, size: 14, color: p.onPrimary, strokeWidth: 2.8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(title, style: t.titleMedium?.copyWith(fontWeight: AppType.heavy)),
              const SizedBox(height: 4),
              Text(body, style: t.bodySmall?.copyWith(color: p.muted, height: 1.4)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Campus picker
// ---------------------------------------------------------------------------

/// Search box, a list of colleges with a round badge, and (when the college has several) campus chips.
/// It edits [selectedCollege] and [selectedCampus] through the callbacks; the screen keeps the answers.
class CollegePicker extends StatefulWidget {
  const CollegePicker({
    super.key,
    required this.colleges,
    required this.selectedCollege,
    required this.selectedCampus,
    required this.onCollege,
    required this.onCampus,
    this.errorText,
  });

  final List<College> colleges;
  final College? selectedCollege;
  final Campus? selectedCampus;
  final ValueChanged<College> onCollege;
  final ValueChanged<Campus> onCampus;
  final String? errorText;

  @override
  State<CollegePicker> createState() => _CollegePickerState();
}

class _CollegePickerState extends State<CollegePicker> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<College> get _shown {
    final q = _query;
    final list = [
      for (final c in widget.colleges)
        if (q.isEmpty || c.name.toLowerCase().contains(q) || (c.shortName ?? '').toLowerCase().contains(q)) c,
    ];
    // The chosen college is always first, so it never hides below the fold.
    final chosen = widget.selectedCollege;
    if (chosen != null && q.isEmpty) {
      list.removeWhere((c) => c.id == chosen.id);
      list.insert(0, chosen);
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final shown = _shown;
    final college = widget.selectedCollege;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search your university or college',
            prefixIcon: Padding(padding: const EdgeInsets.all(Space.md + 2), child: AppIcon(AppIcons.search, size: 20, color: p.muted)),
            prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(() {
                      _search.clear();
                      _query = '';
                    }),
                    icon: AppIcon(AppIcons.x, size: 18, color: p.muted),
                  ),
          ),
        ),
        const SizedBox(height: Space.md),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xl),
            child: Center(child: Text('No college matches "${_search.text.trim()}".', style: t.bodyMedium?.copyWith(color: p.muted))),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 330),
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: shown.length > 5,
              child: ListView.separated(
                controller: _scroll,
                shrinkWrap: true,
                padding: const EdgeInsets.only(right: Space.xs),
                itemCount: shown.length,
                separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                itemBuilder: (context, i) {
                  final c = shown[i];
                  return _CollegeTile(college: c, selected: c.id == college?.id, onTap: () => widget.onCollege(c));
                },
              ),
            ),
          ),
        if (college != null && college.campuses.length > 1) ...[
          const SizedBox(height: Space.xl),
          Text('Which campus?', style: t.titleMedium),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final campus in college.campuses)
                _CampusChip(
                  label: campus.city == null || campus.city!.isEmpty ? campus.name : '${campus.name}, ${campus.city}',
                  selected: widget.selectedCampus?.id == campus.id,
                  onTap: () => widget.onCampus(campus),
                ),
            ],
          ),
        ],
        if (widget.errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Text(widget.errorText!, style: t.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }
}

/// The badge text: the short name when there is one ("MUST"), otherwise the first letters of the words.
String collegeBadgeText(College c) {
  final short = (c.shortName ?? '').trim();
  if (short.isNotEmpty) return short.length > 4 ? short.substring(0, 4).toUpperCase() : short.toUpperCase();
  final words = c.name.split(RegExp(r'\s+')).where((w) => w.length > 2 && w[0].toUpperCase() == w[0]).toList();
  final letters = words.take(3).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
  return letters.isEmpty ? '?' : letters;
}

Color collegeBadgeColor(College c) {
  const colors = [Color(0xFF1E3550), Color(0xFFE8710A), Color(0xFF0F766E), Color(0xFF6D28D9), Color(0xFF15803D), Color(0xFF1D4ED8), Color(0xFFB91C1C)];
  var h = 0;
  for (final u in c.name.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return colors[h % colors.length];
}

class _CollegeTile extends StatelessWidget {
  const _CollegeTile({required this.college, required this.selected, required this.onTap});

  final College college;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final badge = collegeBadgeText(college);
    final n = college.campuses.length;
    return Semantics(
      button: true,
      selected: selected,
      label: '${college.name}, ${n == 1 ? '1 campus' : '$n campuses'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.toggle();
          onTap();
        },
        child: AnimatedContainer(
          duration: _dur(context),
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
          decoration: BoxDecoration(
            borderRadius: Radii.rMd,
            color: selected ? p.primary.withAlpha(14) : p.surface,
            border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: collegeBadgeColor(college)),
                child: Text(
                  badge,
                  maxLines: 1,
                  style: t.labelMedium?.copyWith(color: Colors.white, fontWeight: AppType.heavy, fontSize: badge.length > 3 ? 10 : 12, height: 1),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(college.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: AppType.heavy)),
                    const SizedBox(height: 2),
                    Text(n == 1 ? '1 campus' : '$n campuses', style: t.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: Space.sm),
                AppIcon(AppIcons.check, size: 22, color: p.primary, strokeWidth: 2.6),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CampusChip extends StatelessWidget {
  const _CampusChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: () {
          Haptic.toggle();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: AnimatedContainer(
            duration: _dur(context),
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
            decoration: BoxDecoration(
              borderRadius: Radii.rSm,
              color: selected ? p.primary : Colors.transparent,
              border: Border.all(color: selected ? p.primary : p.border),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(AppIcons.mapPin, size: 16, color: selected ? p.onPrimary : p.muted),
              const SizedBox(width: Space.xs + 2),
              Flexible(child: Text(label, style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink))),
            ]),
          ),
        ),
      ),
    );
  }
}
