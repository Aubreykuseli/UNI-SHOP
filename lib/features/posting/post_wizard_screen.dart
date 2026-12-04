import '../../core/ui/network_banner.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/image_pipeline.dart';
import '../auth/data/catalog_repository.dart';
import '../auth/data/models.dart';
import '../auth/presentation/registration/pickers.dart';
import '../billing/billing_repository.dart';
import '../billing/renew_prompt.dart';
import '../home/data/listings_repository.dart';
import 'location_picker_screen.dart';
import 'post_controller.dart';
import '../../core/ui/app_scaffold.dart';
import '../billing/billing_screen.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/app_spinner.dart';

/// Six step posting wizard. Product and service share the flow; the fields change with the type.
class PostWizardScreen extends StatefulWidget {
  const PostWizardScreen({super.key, this.editing});

  /// When set, the wizard edits this published listing instead of creating a new one.
  final ListingDetail? editing;

  @override
  State<PostWizardScreen> createState() => _PostWizardScreenState();
}

class _PostWizardScreenState extends State<PostWizardScreen> {
  late final PostController _c = widget.editing == null
      ? PostController(locator(), session.profile!, locator())
      : PostController.edit(locator(), session.profile!, locator(), widget.editing!);
  final _keys = List.generate(PostController.stepCount, (_) => GlobalKey<FormState>());
  bool _checking = true;
  bool _hasAccess = true;
  bool _published = false;
  String? _error;

  /// One icon per step, shown above the heading like the sign up steps.
  static const _stepIcons = [
    AppIcons.store, // what are you posting
    AppIcons.pencil, // the basics
    AppIcons.fileText, // details
    AppIcons.camera, // photos
    AppIcons.mapPin, // location and contact
    AppIcons.checkCheck, // review and publish
  ];

  static const _titles = [
    ('What are you posting?', 'Pick one. You can switch before you publish.'),
    ('The basics', 'A clear title and the right category help buyers find you.'),
    ('Details', 'Describe it honestly and set your price.'),
    ('Photos', 'Add photos of your item. The first one is the cover.'),
    ('Location and contact', 'Where buyers can meet you and how they reach you.'),
    ('Review and publish', 'Check everything before it goes live.'),
  ];

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (mounted) setState(() {});
    });
    _start();
  }

  @override
  void dispose() {
    if (!_published) _c.saveDraft();
    _c.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final s = await locator<BillingRepository>().summary();
      if (!mounted) return;
      _c.setPhotoLimit(s.photoLimit);
      if (widget.editing == null && !s.canPost) {
        setState(() {
          _hasAccess = false;
          _checking = false;
        });
        return;
      }
      final saved = widget.editing != null ? null : await _c.findSavedDraft();
      if (!mounted) return;
      setState(() => _checking = false);
      if (saved != null && !saved.isBlank) {
        final resume = await showAppSheet<bool>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          builder: (c) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                SheetHeading(icon: AppIcons.fileText, title: 'Resume your draft?', message: saved.title.trim().isEmpty ? 'You have an unfinished listing.' : 'You have an unfinished listing: "${saved.title}".'),
                const SizedBox(height: Space.xl),
                SheetActions(
                  primary: AppButton(label: 'Resume draft', onPressed: () => Navigator.pop(c, true)),
                  secondary: AppButton(label: 'Start a new listing', variant: AppButtonVariant.outlined, onPressed: () => Navigator.pop(c, false)),
                ),
              ]),
            ),
          ),
        );
        if (resume == true) {
          await _c.resume();
        } else {
          await _c.discardSavedDraft();
        }
      }
    } catch (e, st) {
      reportError(e, st, where: 'post_start');
      if (mounted) setState(() => _checking = false);
    }
  }

  bool get _isLast => _c.index == PostController.stepCount - 1;

  bool _stepReady() {
    switch (_c.index) {
      case 3:
        return !_c.uploading && _c.doneCount >= 1 && !_c.hasFailed;
      case 5:
        return !_c.uploading;
      default:
        return true;
    }
  }

  Future<void> _next() async {
    final i = _c.index;
    if (!(_keys[i].currentState?.validate() ?? true)) {
      Haptic.error();
      return;
    }
    if (i == 3 && !_stepReady()) {
      setState(() => _error = _c.uploading ? 'Wait for the photos to finish uploading.' : _c.hasFailed ? 'Try again or remove the photos that failed.' : 'Add at least one photo.');
      Haptic.error();
      return;
    }
    if (i == 4 && session.profile?.campusId == null) {
      setState(() => _error = 'Your profile has no campus. Complete your profile first.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_isLast) {
      Haptic.tap();
      _c.goNext();
      return;
    }
    _c.setBusy(true);
    try {
      await _c.publish();
      _published = true;
      if (!mounted) return;
      Haptic.success();
      Navigator.of(context).pop(true);
      showAppMessage(widget.editing != null ? 'Changes saved.' : 'Your listing is live.');
    } catch (e, st) {
      Haptic.error();
      final msg = e.toString().toLowerCase();
      if (mounted) {
        setState(() {
          if (msg.contains('listing_limit') || msg.contains('row-level security') || msg.contains('42501')) {
            _hasAccess = false;
          }
          _error = friendlyMessage(e);
        });
      }
      reportError(e, st, where: 'publish');
    } finally {
      if (mounted) _c.setBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (_checking) return const AppScaffold(body: Center(child: AppSpinner()));
    if (!_hasAccess) {
      return AppScaffold(
        appBar: AppBar(leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.pop(context), icon: AppIcon(AppIcons.arrowLeft, color: p.ink))),
        body: const SafeArea(child: SingleChildScrollView(padding: EdgeInsets.all(Space.xl), child: Align(alignment: Alignment.topCenter, child: RenewPrompt(title: 'Free listing limit reached', message: 'You have 4 live listings, the free limit for products and services together. Choose a plan to post more, or mark a listing as sold or archive it to free a slot. Your drafts are saved.')))),
      );
    }

    var (title, subtitle) = _titles[_c.index];
    if (widget.editing != null && _c.index == 0) {
      title = 'Listing type';
      subtitle = 'The type cannot change on a published listing. Continue to edit the rest.';
    }
    if (widget.editing != null && _c.index == 5) subtitle = 'Check your changes. They go live as soon as you save.';
    final blocked = _c.hasFlags || (_c.index == 3 && _c.uploading);
    // On the website the buttons sit at the end of the page content instead of pinned to the bottom of the window.
    final actionBar = Container(
              decoration: kIsWeb ? null : BoxDecoration(border: Border(top: BorderSide(color: p.border))),
              child: ContentWidth(
                padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.md),
                child: Row(children: [
                  if (_c.index > 0) ...[
                    Expanded(child: AppButton(label: 'Back', variant: AppButtonVariant.outlined, onPressed: _c.busy ? null : _c.goBack)),
                    const SizedBox(width: Space.md),
                  ],
                  Expanded(flex: 2, child: AppButton(label: _isLast ? (widget.editing != null ? 'Save changes' : 'Publish listing') : 'Next', loading: _c.busy, onPressed: blocked ? null : _next)),
                ]),
              ),
            );

    return PopScope(
      canPop: _c.index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_c.busy) _c.goBack();
      },
      child: AppScaffold(
        showBanner: false,
        body: SafeArea(
          child: Column(children: [
            ContentWidth(
              padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.xl, 0),
              child: Row(children: [
                IconButton(tooltip: 'Back', onPressed: _c.busy ? null : () => _c.index == 0 ? Navigator.of(context).maybePop() : _c.goBack(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
                Expanded(
                  child: Semantics(
                    label: 'Step ${_c.index + 1} of ${PostController.stepCount}',
                    child: Row(children: [
                      for (var i = 0; i < PostController.stepCount; i++) ...[
                        Expanded(child: AnimatedContainer(duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 250), height: 5, decoration: BoxDecoration(color: i <= _c.index ? p.accent : p.border, borderRadius: BorderRadius.circular(3)))),
                        if (i < PostController.stepCount - 1) const SizedBox(width: Space.xs),
                      ],
                    ]),
                  ),
                ),
                const SizedBox(width: Space.md),
                Text('${_c.index + 1}/${PostController.stepCount}', style: context.text.labelMedium?.copyWith(color: p.muted)),
              ]),
            ),
            const NetworkBanner(),
            Expanded(
              // Centred between the progress bar and the buttons, like the sign in and sign up screens.
              // Taller steps (photos, details) fill the space and scroll.
              child: Center(
                child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ContentWidth(
                  // The review step is wider so its details can sit in a second column.
                  maxWidth: _isLast ? 860 : 480,
                  child: AnimatedSwitcher(
                    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
                    transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: SlideTransition(position: Tween(begin: Offset(_c.forward ? 0.05 : -0.05, 0), end: Offset.zero).animate(anim), child: child)),
                    layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
                    child: Column(
                      key: ValueKey(_c.index),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: Space.lg),
                        AuthIcon(_stepIcons[_c.index]),
                        const SizedBox(height: Space.lg),
                        ScreenHeading(title, subtitle: subtitle, centered: true),
                        const SizedBox(height: Space.xl),
                        _body(),
                        if (_error != null) ...[const SizedBox(height: Space.lg), InlineNotice(_error!)],
                        const SizedBox(height: Space.xl),
                      ],
                    ),
                  ),
                ),
                if (kIsWeb) actionBar,
                ]),
              ),
              ),
            ),
            if (!kIsWeb) actionBar,
          ]),
        ),
      ),
    );
  }

  Widget _body() => switch (_c.index) {
        0 => _TypeStep(c: _c, locked: widget.editing != null),
        1 => _BasicsStep(c: _c, formKey: _keys[1]),
        2 => _DetailsStep(c: _c, formKey: _keys[2]),
        3 => _PhotosStep(c: _c),
        4 => _LocationStep(c: _c),
        _ => _ReviewStep(c: _c),
      };
}

// 1. Type ---------------------------------------------------------------------------------
class _TypeStep extends StatelessWidget {
  const _TypeStep({required this.c, this.locked = false});
  final PostController c;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _Choice(icon: AppIcons.bag, title: 'A product', body: 'Something you want to sell: books, electronics, clothes, furniture.', selected: c.draft.type == 'product', onTap: locked ? () {} : () => c.setType('product')),
      const SizedBox(height: Space.md),
      _Choice(icon: AppIcons.wrench, title: 'A service', body: 'Something you do for others: tutoring, printing, repairs, delivery.', selected: c.draft.type == 'service', onTap: locked ? () {} : () => c.setType('service')),
    ]);
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.icon, required this.title, required this.body, required this.selected, required this.onTap});
  final String icon;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $body',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.toggle();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rMd, color: selected ? p.surfaceAlt : null, border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2 : 1)),
          child: Row(children: [
            AppIcon(icon, size: 28, color: selected ? p.primary : p.muted),
            const SizedBox(width: Space.lg),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.text.titleMedium), const SizedBox(height: 2), Text(body, style: context.text.bodySmall)])),
            if (selected) AppIcon(AppIcons.check, color: p.primary),
          ]),
        ),
      ),
    );
  }
}

// 2. Basics -------------------------------------------------------------------------------
class _BasicsStep extends StatefulWidget {
  const _BasicsStep({required this.c, required this.formKey});
  final PostController c;
  final GlobalKey<FormState> formKey;

  @override
  State<_BasicsStep> createState() => _BasicsStepState();
}

class _BasicsStepState extends State<_BasicsStep> {
  final _catalog = locator<CatalogRepository>();
  late Future<List<Category>> _cats = _catalog.categories();

  PostController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Form(
      key: widget.formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppTextField(
          label: 'Title',
          icon: AppIcons.pencil,
          initialValue: c.draft.title,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          validator: (v) => (v ?? '').trim().length < 3 ? 'Use at least 3 characters.' : null,
          moderated: true,
          onFlagChanged: (f) => c.setFlag('title', f),
          onChanged: (v) {
            c.draft.title = v;
            c.touch();
          },
        ),
        const SizedBox(height: Space.lg),
        FutureBuilder<List<Category>>(
          future: _cats,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 56);
            if (snap.hasError || (snap.data ?? []).isEmpty) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const InlineNotice('We could not load categories. Check your connection and try again.'),
                const SizedBox(height: Space.md),
                AppButton(label: 'Try again', variant: AppButtonVariant.outlined, expand: false, onPressed: () => setState(() {
                  _cats = _catalog.categories(refresh: true);
                })),
              ]);
            }
            final cats = snap.data!;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectField<Category>(
                label: 'Category',
                icon: AppIcons.grid,
                value: cats.where((x) => x.id == c.draft.categoryId).firstOrNull,
                display: (x) => x.name,
                emptyError: 'Choose a category.',
                onOpen: (ctx) => showSearchSheet<Category>(ctx, title: 'Category', items: cats, labelOf: (x) => x.name),
                onSelected: (x) => setState(() {
                  if (c.draft.categoryId != x.id) {
                    c.draft.subcategoryId = null;
                    c.draft.subcategoryName = null;
                  }
                  c.draft.categoryId = x.id;
                  c.draft.categoryName = x.name;
                  c.touch();
                }),
              ),
              if (c.draft.categoryId != null) ...[
                const SizedBox(height: Space.lg),
                FutureBuilder<List<Category>>(
                  key: ValueKey(c.draft.categoryId),
                  future: _catalog.subcategories(c.draft.categoryId!),
                  builder: (context, s) {
                    final subs = s.data ?? const <Category>[];
                    if (subs.isEmpty) return const SizedBox.shrink();
                    return SelectField<Category>(
                      key: ValueKey('sub-${c.draft.categoryId}-${c.draft.subcategoryId}'),
                      label: 'Subcategory (optional)',
                      optional: true,
                      icon: AppIcons.grid,
                      value: subs.where((x) => x.id == c.draft.subcategoryId).firstOrNull,
                      display: (x) => x.name,
                      onOpen: (ctx) => showSearchSheet<Category>(ctx, title: 'Subcategory', items: subs, labelOf: (x) => x.name),
                      onSelected: (x) => setState(() {
                        c.draft.subcategoryId = x.id;
                        c.draft.subcategoryName = x.name;
                        c.touch();
                      }),
                    );
                  },
                ),
              ],
            ]);
          },
        ),
        const SizedBox(height: Space.xl),
        Text(c.isService ? 'How do you charge?' : 'Condition', style: context.text.titleMedium),
        const SizedBox(height: Space.md),
        FormField<String>(
          initialValue: c.isService ? c.draft.pricingModel : c.draft.condition,
          validator: (_) => (c.isService ? c.draft.pricingModel : c.draft.condition) == null ? (c.isService ? 'Choose a pricing model.' : 'Choose a condition.') : null,
          builder: (state) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Builder(builder: (context) {
              final options = c.isService
                  ? const [('fixed', 'Fixed price'), ('hourly', 'Per hour'), ('daily', 'Per day'), ('negotiable', 'Negotiable')]
                  : const [('new', 'New'), ('like_new', 'Like new'), ('used', 'Used'), ('for_parts', 'For parts')];
              final current = c.isService ? c.draft.pricingModel : c.draft.condition;
              Widget pill((String, String) o) => _Pill(
                    label: o.$2,
                    selected: current == o.$1,
                    onTap: () {
                      c.isService ? c.draft.pricingModel = o.$1 : c.draft.condition = o.$1;
                      c.touch();
                      state.didChange(o.$1);
                    },
                  );
              // Two rows of two, equal widths.
              return Column(children: [
                for (var i = 0; i < options.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: Space.sm),
                  Row(children: [
                    Expanded(child: pill(options[i])),
                    const SizedBox(width: Space.sm),
                    Expanded(child: i + 1 < options.length ? pill(options[i + 1]) : const SizedBox.shrink()),
                  ]),
                ],
              ]);
            }),
            if (state.hasError) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text(state.errorText!, style: context.text.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700))),
          ]),
        ),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});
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
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rSm, color: selected ? p.primary : Colors.transparent, border: Border.all(color: selected ? p.primary : p.border)),
          child: Text(label, style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink)),
        ),
      ),
    );
  }
}

// 3. Details ------------------------------------------------------------------------------
class _DetailsStep extends StatefulWidget {
  const _DetailsStep({required this.c, required this.formKey});
  final PostController c;
  final GlobalKey<FormState> formKey;

  @override
  State<_DetailsStep> createState() => _DetailsStepState();
}

class _DetailsStepState extends State<_DetailsStep> {
  PostController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    final priceOptional = c.isService && c.draft.pricingModel == 'negotiable';
    return Form(
      key: widget.formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppTextField(
          label: 'Description',
          icon: AppIcons.fileText,
          initialValue: c.draft.description,
          minLines: 4,
          maxLines: 8,
          maxLength: 4000,
          textCapitalization: TextCapitalization.sentences,
          helper: c.isService ? 'What you offer, your experience, and how it works.' : 'Size, brand, age, any faults and why you are selling.',
          validator: (v) => (v ?? '').trim().length < 10 ? 'Write at least 10 characters.' : null,
          moderated: true,
          onFlagChanged: (f) => c.setFlag('description', f),
          onChanged: (v) {
            c.draft.description = v;
            c.touch();
          },
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: priceOptional ? 'Price in MWK (optional)' : 'Price in MWK',
          initialValue: c.draft.price,
          icon: AppIcons.tag,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return priceOptional ? null : 'Enter a price.';
            final n = int.tryParse(t);
            return (n == null || n < 0) ? 'Enter a valid price.' : null;
          },
          onChanged: (v) {
            c.draft.price = v;
            c.touch();
          },
        ),
        const SizedBox(height: Space.sm),
        if (!c.isService)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Price is negotiable', style: context.text.titleMedium),
            value: c.draft.negotiable,
            onChanged: (v) {
              Haptic.toggle();
              setState(() => c.draft.negotiable = v);
              c.touch();
            },
          ),
        const SizedBox(height: Space.sm),
        if (c.isService)
          AppTextField(
            label: 'Availability',
            icon: AppIcons.clock,
            initialValue: c.draft.availability,
            maxLength: 120,
            helper: 'For example: weekdays after 4pm, weekends all day.',
            moderated: true,
            onFlagChanged: (f) => c.setFlag('availability', f),
            onChanged: (v) {
              c.draft.availability = v;
              c.touch();
            },
          )
        else
          AppTextField(
            label: 'Quantity available',
            icon: AppIcons.box,
            initialValue: c.draft.quantity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            validator: (v) => (int.tryParse((v ?? '').trim()) ?? 0) < 1 ? 'Enter at least 1.' : null,
            onChanged: (v) {
              c.draft.quantity = v;
              c.touch();
            },
          ),
      ]),
    );
  }
}

// 4. Photos -------------------------------------------------------------------------------
class _PhotosStep extends StatefulWidget {
  const _PhotosStep({required this.c});
  final PostController c;

  @override
  State<_PhotosStep> createState() => _PhotosStepState();
}

class _PhotosStepState extends State<_PhotosStep> {
  bool _picking = false;

  PostController get c => widget.c;

  Future<void> _add(bool camera) async {
    setState(() => _picking = true);
    try {
      final room = c.maxPhotos - c.photos.length;
      if (camera) {
        final one = await ImagePipeline.pickCamera();
        if (one != null) await c.addImages([one]);
      } else if (room == 1) {
        final one = await ImagePipeline.pickGalleryOne();
        if (one != null) await c.addImages([one]);
      } else {
        final many = await ImagePipeline.pickMany(limit: room > 12 ? 12 : room);
        await c.addImages(many);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final full = c.photos.length >= c.maxPhotos;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (c.photos.isNotEmpty) ...[
        SizedBox(
          height: 128,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: false,
            itemCount: c.photos.length,
            onReorder: c.reorder,
            proxyDecorator: (child, _, __) => Material(color: Colors.transparent, child: child),
            itemBuilder: (_, i) {
              final s = c.photos[i];
              return Padding(
                key: ValueKey(s.id),
                padding: const EdgeInsets.only(right: Space.md),
                child: ReorderableDragStartListener(index: i, child: _PhotoTile(slot: s, cover: i == 0, c: c)),
              );
            },
          ),
        ),
        const SizedBox(height: Space.sm),
        Text('Hold and drag to reorder. The first photo is the cover. Tap the cross to cancel an upload or remove a photo.', style: context.text.bodySmall),
        const SizedBox(height: Space.md),
        if (c.photos.any((x) => x.state != PhotoState.failed) && (c.uploading || c.doneCount > 0))
          Semantics(
            label: 'Upload ${(c.uploadProgress * 100).round()} percent',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: c.uploadProgress, minHeight: 6, backgroundColor: p.border, color: p.accent)),
              const SizedBox(height: Space.xs),
              Text(c.uploading ? 'Uploading ${(c.uploadProgress * 100).round()}%  (${c.doneCount} of ${c.photos.length} done)' : 'All photos uploaded', style: context.text.bodySmall),
            ]),
          ),
        const SizedBox(height: Space.lg),
      ],
      Row(children: [
        Expanded(child: AppButton(label: 'Gallery', variant: AppButtonVariant.outlined, loading: _picking, leading: AppIcon(AppIcons.image, size: 18, color: p.ink), onPressed: full ? null : () => _add(false))),
        const SizedBox(width: Space.md),
        Expanded(child: AppButton(label: 'Camera', variant: AppButtonVariant.outlined, leading: AppIcon(AppIcons.camera, size: 18, color: p.ink), onPressed: (full || _picking) ? null : () => _add(true))),
      ]),
      const SizedBox(height: Space.md),
      Text(c.unlimitedPhotos ? '${c.photos.length} photos. Your plan has no photo limit.' : '${c.photos.length} of ${c.maxPhotos} photos on the free plan.', style: context.text.bodySmall),
      if (!c.unlimitedPhotos) ...[
        const SizedBox(height: Space.sm),
        Semantics(
          button: true,
          label: 'Subscribe for unlimited photos',
          child: InkWell(
            borderRadius: Radii.rSm,
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillingScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              child: Row(children: [
                AppIcon(AppIcons.card, size: 18, color: p.link),
                const SizedBox(width: Space.sm),
                Expanded(child: Text('Subscribe to add as many photos as you need.', style: context.text.labelLarge?.copyWith(color: p.link))),
                AppIcon(AppIcons.chevronRight, size: 18, color: p.link),
              ]),
            ),
          ),
        ),
      ],
      const SizedBox(height: Space.sm),
      Text('Photos are uploaded exactly as you choose them, with no resizing or compression.', style: context.text.bodySmall),
    ]);
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.slot, required this.cover, required this.c});
  final PhotoSlot slot;
  final bool cover;
  final PostController c;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 112,
      child: Stack(fit: StackFit.expand, children: [
        ClipRRect(
          borderRadius: Radii.rMd,
          child: slot.preview.isEmpty ? Container(color: p.surfaceAlt, child: AppIcon(AppIcons.image, color: p.muted)) : Image.memory(slot.preview, fit: BoxFit.cover),
        ),
        if (slot.state == PhotoState.uploading)
          Semantics(
            label: 'Uploading ${(slot.progress * 100).round()} percent',
            child: Container(
              decoration: BoxDecoration(color: p.ink.withOpacity(0.55), borderRadius: Radii.rMd),
              alignment: Alignment.center,
              child: Stack(alignment: Alignment.center, children: [
                AppSpinner(size: 40, color: Colors.white, trackColor: Colors.white24, value: slot.progress == 0 ? null : slot.progress),
                Text('${(slot.progress * 100).round()}%', style: context.text.labelSmall?.copyWith(color: Colors.white)),
              ]),
            ),
          ),
        if (slot.state == PhotoState.failed)
          Semantics(
            button: true,
            label: 'Upload failed. Tap to try again.',
            child: GestureDetector(
              onTap: () => c.retry(slot),
              child: Container(decoration: BoxDecoration(color: p.ink.withOpacity(0.7), borderRadius: Radii.rMd), alignment: Alignment.center, child: Column(mainAxisSize: MainAxisSize.min, children: [AppIcon(AppIcons.refresh, color: Colors.white), const SizedBox(height: 4), Text('Try again', style: context.text.labelMedium?.copyWith(color: Colors.white))])),
            ),
          ),
        if (cover)
          Positioned(left: 6, top: 6, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: p.accent, borderRadius: Radii.rSm), child: Text('Cover', style: context.text.labelSmall?.copyWith(color: p.onAccent)))),
        Positioned(
          right: 2,
          top: 2,
          child: Semantics(
            button: true,
            label: slot.state == PhotoState.uploading ? 'Cancel upload' : 'Remove photo',
            child: InkWell(
              onTap: () {
                Haptic.tap();
                c.remove(slot);
              },
              child: Container(height: 32, width: 32, alignment: Alignment.center, child: Container(height: 24, width: 24, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle), child: Center(child: AppIcon(AppIcons.x, size: 14, color: p.bg)))),
            ),
          ),
        ),
        if (!cover && slot.state == PhotoState.done)
          Positioned(
            left: 4,
            right: 4,
            bottom: 4,
            child: Semantics(
              button: true,
              label: 'Set as cover',
              child: InkWell(
                borderRadius: Radii.rSm,
                onTap: () {
                  Haptic.tap();
                  c.makeCover(slot);
                },
                child: Container(height: 26, alignment: Alignment.center, decoration: BoxDecoration(color: p.ink.withOpacity(0.78), borderRadius: Radii.rSm), child: Text('Set cover', style: context.text.labelSmall?.copyWith(color: p.bg))),
              ),
            ),
          ),
      ]),
    );
  }
}

// 5. Location and contact -----------------------------------------------------------------
class _LocationStep extends StatefulWidget {
  const _LocationStep({required this.c});
  final PostController c;

  @override
  State<_LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends State<_LocationStep> {
  PostController get c => widget.c;

  Future<void> _pickPin() async {
    final initial = c.draft.lat == null ? null : LatLng(c.draft.lat!, c.draft.lng!);
    final r = await Navigator.of(context).push<PickedLocation>(MaterialPageRoute(builder: (_) => LocationPickerScreen(initial: initial)));
    if (r == null) return;
    setState(() {
      c.draft.customPin = true;
      c.draft.lat = r.point.latitude;
      c.draft.lng = r.point.longitude;
      c.draft.locationLabel = r.label;
    });
    c.touch();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final profile = c.profile;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Choice(
        icon: AppIcons.cap,
        title: 'My campus',
        body: [profile.campusName, profile.collegeName].whereType<String>().join(', ').isEmpty ? 'From your profile' : [profile.campusName, profile.collegeName].whereType<String>().join(', '),
        selected: !c.draft.customPin,
        onTap: () {
          setState(() => c.draft.customPin = false);
          c.touch();
        },
      ),
      const SizedBox(height: Space.md),
      _Choice(
        icon: AppIcons.mapPin,
        title: 'A specific meeting spot',
        body: c.draft.customPin && c.draft.lat != null ? (c.draft.locationLabel ?? 'Pin dropped on the map') : 'Drop a pin so buyers can see a route and travel time.',
        selected: c.draft.customPin,
        onTap: _pickPin,
      ),
      if (c.draft.customPin && c.draft.lat != null) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _pickPin, child: const Text('Change pin'))),
      const SizedBox(height: Space.xl),
      Text('Contact', style: context.text.titleMedium),
      const SizedBox(height: Space.md),
      Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [AppIcon(AppIcons.phone, size: 20, color: p.primary), const SizedBox(width: Space.md), Expanded(child: Text(profile.sellerWhatsapp ?? 'No WhatsApp number on your profile', style: context.text.titleMedium))]),
          const SizedBox(height: Space.sm),
          Text('Buyers can message you in the app or open WhatsApp with this number. Your number is only shared with signed-in buyers who tap WhatsApp.', style: context.text.bodySmall),
        ]),
      ),
    ]);
  }
}

// 6. Review -------------------------------------------------------------------------------
class _ReviewStep extends StatelessWidget {
  const _ReviewStep({required this.c});
  final PostController c;

  static String _rowIcon(String label) => switch (label) {
        'Type' => AppIcons.store,
        'Category' => AppIcons.grid,
        'Pricing' || 'Price' => AppIcons.tag,
        'Condition' => AppIcons.shieldCheck,
        'Quantity' => AppIcons.box,
        'Photos' => AppIcons.camera,
        _ => AppIcons.mapPin,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = c.draft;
    final rows = <(String, String)>[
      ('Type', d.type == 'service' ? 'Service' : 'Product'),
      ('Category', [d.categoryName, d.subcategoryName].whereType<String>().join(', ')),
      (c.isService ? 'Pricing' : 'Condition', c.isService ? (d.pricingModel ?? '') : (d.condition ?? '').replaceAll('_', ' ')),
      ('Price', d.price.trim().isEmpty ? 'On request' : formatMwk(int.tryParse(d.price) ?? 0)),
      if (!c.isService) ('Quantity', d.quantity),
      ('Photos', '${c.doneCount}'),
      ('Meeting spot', d.customPin ? (d.locationLabel ?? 'Dropped pin') : (c.profile.campusName ?? 'My campus')),
    ];
    final photo = c.photos.isNotEmpty && c.photos.first.preview.isNotEmpty ? c.photos.first.preview : null;

    Widget summary({required int descLines, required double photoRatio}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (photo != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: ClipRRect(borderRadius: Radii.rMd, child: AspectRatio(aspectRatio: photoRatio, child: Image.memory(photo, fit: BoxFit.cover, width: double.infinity))),
            ),
          Text(d.title, style: context.text.titleLarge),
          const SizedBox(height: Space.sm),
          Text(d.description, maxLines: descLines, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium),
        ]);

    Widget card(Widget child) => Container(
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
          padding: const EdgeInsets.all(Space.lg),
          child: child,
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, box) {
        // Wide: the listing on the left, its details on the right. Narrow: one card, with the details in two
        // short columns so the step is not a long list.
        if (box.maxWidth >= 640) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 5, child: card(summary(descLines: 8, photoRatio: 1.6))),
            const SizedBox(width: Space.lg),
            Expanded(
              flex: 4,
              child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.md),
                  _ReviewDetail(label: rows[i].$1, value: rows[i].$2, icon: _rowIcon(rows[i].$1)),
                ],
              ])),
            ),
          ]);
        }
        final half = (box.maxWidth - Space.lg * 2 - Space.md) / 2;
        return card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          summary(descLines: 3, photoRatio: 2.2),
          const SizedBox(height: Space.lg),
          Wrap(spacing: Space.md, runSpacing: Space.md, children: [
            for (final r in rows)
              SizedBox(
                width: r.$1 == 'Meeting spot' || r.$1 == 'Category' ? half * 2 + Space.md : half,
                child: _ReviewDetail(label: r.$1, value: r.$2, icon: _rowIcon(r.$1)),
              ),
          ]),
        ]));
      }),
      const SizedBox(height: Space.md),
      Text('By publishing you confirm this is yours to sell or offer and follows the community rules. Listings are checked for prohibited content.', style: context.text.bodySmall),
    ]);
  }
}

/// One detail on the review step: a small icon, the label in muted text and the value under it.
class _ReviewDetail extends StatelessWidget {
  const _ReviewDetail({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(icon, size: 18, color: p.muted)),
      const SizedBox(width: Space.sm),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: context.text.bodySmall?.copyWith(color: p.muted)),
          Text(value, style: context.text.titleMedium),
        ]),
      ),
    ]);
  }
}
