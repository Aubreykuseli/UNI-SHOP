import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/di/service_locator.dart';
import '../../core/services/action_queue.dart';
import '../../core/services/analytics_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/ui/verified_badge.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../auth/presentation/auth_helpers.dart';
import '../auth/presentation/registration/user_avatar.dart';
import '../chat/chat_repository.dart';
import '../chat/chat_screen.dart';
import '../home/data/listings_repository.dart';
import '../home/presentation/listing_card.dart';
import '../posting/post_wizard_screen.dart';
import '../profile/presentation/public_profile_screen.dart';
import 'detail_map.dart';
import 'gallery.dart';
import 'report_sheet.dart';
import 'reviews_section.dart';
import '../../core/services/recently_viewed.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/navigation/app_navigator.dart';

class ListingDetailScreen extends StatefulWidget {
  const ListingDetailScreen({super.key, required this.listingId});
  final String listingId;

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  final _repo = locator<ListingsRepository>();
  final _analytics = locator<AnalyticsService>();
  ListingDetail? _d;
  List<Listing> _related = const [];
  bool _loading = true;
  bool _error = false;
  bool _fav = false;
  bool _busyMessage = false;
  bool _busyWhatsapp = false;
  late final LiveSubscription _live;
  DateTime _favTouched = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _load();
    _live = liveRefresh({Topic.listings, Topic.favorites}, _reloadQuietly, every: const Duration(seconds: 2));
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }

  /// The listing changed on the server (price edited, marked sold, hidden): update in place, no spinner.
  Future<void> _reloadQuietly() async {
    if (_loading || !mounted) return;
    try {
      final d = await _repo.detail(widget.listingId);
      if (!mounted) return;
      final justTapped = DateTime.now().difference(_favTouched) < const Duration(seconds: 6);
      setState(() {
        _d = d;
        _error = false;
        if (!justTapped) _fav = d?.isFavorite ?? _fav;
      });
    } catch (_) {/* keep what is shown */}
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final d = await _repo.detail(widget.listingId);
      if (!mounted) return;
      setState(() {
        _d = d;
        _fav = d?.isFavorite ?? false;
        _loading = false;
      });
      if (d != null) {
        _analytics.track(d.id, 'view', once: true);
        RecentlyViewed.record(d).catchError((_) {});
        _repo.related(d.id).then((r) {
          if (mounted) setState(() => _related = r);
        }).catchError((_) {});
      }
    } catch (e, st) {
      reportError(e, st, where: 'detail_load');
      if (mounted) setState(() => (_loading = false, _error = true));
    }
  }

  String get _shareText {
    final d = _d!;
    final price = d.price == null ? '' : ' (${formatMwk(d.price!)})';
    return 'Check out "${d.title}"$price on UNI-SHOP: ${AppConfig.shareBaseUrl}/${d.id}';
  }

  Future<void> _toggleFav() async {
    if (_d?.isOwner ?? false) return; // you cannot save your own listing
    if (!await requireAuth(context, reason: 'Create an account to save items.')) return;
    final next = !_fav;
    _favTouched = DateTime.now();
    setState(() => _fav = next);
    Haptic.toggle();
    try {
      final sentNow = await locator<ActionQueue>().run('favorite', {'listing_id': _d!.id, 'on': next});
      if (!sentNow && mounted) showAppSnack(context, 'Saved on this phone. It will sync when you are back online.');
    } catch (e) {
      if (mounted) {
        setState(() => _fav = !next);
        showAppSnack(context, friendlyMessage(e), isError: true);
      }
    }
  }

  Future<void> _share() async {
    _analytics.track(_d!.id, 'share');
    await Share.share(_shareText, subject: _d!.title);
  }

  Future<void> _message() async {
    if (!await requireAuth(context, reason: 'Create an account to message sellers.')) return;
    _analytics.track(_d!.id, 'message_click');
    setState(() => _busyMessage = true);
    try {
      final id = await locator<ChatRepository>().startConversation(_d!.id);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(conversationId: id)));
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'start_conversation');
    } finally {
      if (mounted) setState(() => _busyMessage = false);
    }
  }

  Future<void> _whatsapp() async {
    if (!await requireAuth(context, reason: 'Create an account to contact sellers.')) return;
    _analytics.track(_d!.id, 'whatsapp_click');
    setState(() => _busyWhatsapp = true);
    try {
      final number = await _repo.sellerContact(_d!.id);
      if (number == null || number.isEmpty) throw const AppException('The seller has no WhatsApp number on file. Use Message instead.');
      final d = _d!;
      final text = 'Hi, I am interested in "${d.title}"${d.price == null ? '' : ' (${formatMwk(d.price!)})'} on UNI-SHOP. ${AppConfig.shareBaseUrl}/${d.id}';
      final uri = Uri.parse('https://wa.me/${number.replaceAll('+', '')}?text=${Uri.encodeComponent(text)}');
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw const AppException('WhatsApp could not be opened on this phone.');
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'whatsapp');
    } finally {
      if (mounted) setState(() => _busyWhatsapp = false);
    }
  }

  String _price(ListingDetail d) {
    if (d.price == null) return 'Price on request';
    final suffix = switch (d.pricingModel) { 'hourly' => ' / hour', 'daily' => ' / day', _ => '' };
    return '${formatMwk(d.price!)}$suffix';
  }

  static const _conditions = {'new': 'New', 'like_new': 'Like new', 'used': 'Used', 'for_parts': 'For parts'};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = _d;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
        actions: d == null
            ? null
            : [
                if (!d.isOwner)
                  IconButton(tooltip: _fav ? 'Remove from saved' : 'Save', onPressed: _toggleFav, icon: AppIcon(AppIcons.heart, color: _fav ? Brand.orange : p.ink, filled: _fav)),
                IconButton(tooltip: 'Share', onPressed: _share, icon: AppIcon(AppIcons.share, color: p.ink)),
                if (!d.isOwner)
                  IconButton(tooltip: 'Report listing', onPressed: () => showReportSheet(context, targetType: 'listing', targetId: d.id, title: 'Report this listing'), icon: AppIcon(AppIcons.flag, color: p.ink)),
              ],
      ),
      body: _loading
          ? const _DetailSkeleton()
          : _error
              ? StateMessage.loadFailed(what: 'this listing', onRetry: _load)
              : d == null
                  ? StateMessage(icon: AppIcons.alert, title: 'Listing not available', message: 'It may have been sold, removed, or the seller is not active right now.', actionLabel: 'Browse listings', onAction: () => AppNavigator.goToTab(AppNavigator.tabBrowse))
                  : SafeArea(
                      child: Column(children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 640),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  ListingGallery(images: d.imagePaths, thumbs: d.thumbPaths),
                                  Padding(
                                    padding: const EdgeInsets.all(Space.lg),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      if (d.status != 'active')
                                        Padding(padding: const EdgeInsets.only(bottom: Space.md), child: InlineNotice(d.status == 'sold' ? 'This item is marked as sold.' : 'This listing is hidden from other students.', isError: false)),
                                      Text(d.title, style: context.text.headlineMedium),
                                      const SizedBox(height: Space.sm),
                                      Row(children: [
                                        Text(_price(d), style: context.text.headlineSmall?.copyWith(color: p.link)),
                                        if (d.negotiable || d.pricingModel == 'negotiable') ...[
                                          const SizedBox(width: Space.md),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                                            decoration: BoxDecoration(borderRadius: Radii.rSm, border: Border.all(color: p.border)),
                                            child: Text('Negotiable', style: context.text.labelMedium),
                                          ),
                                        ],
                                      ]),
                                      const SizedBox(height: Space.lg),
                                      _Facts(d, _conditions),
                                      if ((d.description ?? '').isNotEmpty) ...[
                                        const SizedBox(height: Space.xl),
                                        Text('Description', style: context.text.titleLarge),
                                        const SizedBox(height: Space.sm),
                                        Text(d.description!, style: context.text.bodyLarge),
                                      ],
                                      const SizedBox(height: Space.xl),
                                      InkWell(
                                        borderRadius: Radii.rMd,
                                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: d.sellerId))),
                                        child: _SellerCard(d),
                                      ),
                                      if (d.latitude != null && d.longitude != null) ...[
                                        const SizedBox(height: Space.xl),
                                        DetailMapSection(listingId: d.id, seller: LatLng(d.latitude!, d.longitude!), label: d.locationLabel ?? d.campus),
                                      ] else if (d.campus != null) ...[
                                        const SizedBox(height: Space.xl),
                                        Text('Where to meet', style: context.text.titleLarge),
                                        const SizedBox(height: Space.sm),
                                        Row(children: [AppIcon(AppIcons.mapPin, size: 18, color: p.primary), const SizedBox(width: Space.sm), Expanded(child: Text('${d.campus}${d.college == null ? '' : ', ${d.college}'}', style: context.text.bodyLarge))]),
                                      ],
                                      const SizedBox(height: Space.xl),
                                      ReviewsSection(detail: d, onChanged: _load),
                                      if (_related.isNotEmpty) ...[
                                        const SizedBox(height: Space.xl),
                                        Text('Related items', style: context.text.titleLarge),
                                        const SizedBox(height: Space.md),
                                        ListingRail(items: _related, padding: EdgeInsets.zero),
                                      ],
                                      const SizedBox(height: Space.xl),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        ),
                        if (d.isOwner)
                          Container(
                            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border)), color: p.surface),
                            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
                            child: ContentWidth(
                              maxWidth: 640,
                              padding: EdgeInsets.zero,
                              child: AppButton(label: 'Edit listing', variant: AppButtonVariant.outlined, onPressed: () async {
                                final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PostWizardScreen(editing: d)));
                                if (saved == true) _load();
                              }),
                            ),
                          ),
                        if (!d.isOwner && d.status == 'active')
                          Container(
                            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border)), color: p.surface),
                            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
                            child: ContentWidth(
                              maxWidth: 640,
                              padding: EdgeInsets.zero,
                              child: Row(children: [
                                AppIconButton(icon: AppIcons.whatsapp, label: 'Chat on WhatsApp', loading: _busyWhatsapp, onPressed: _whatsapp),
                                const SizedBox(width: Space.md),
                                Expanded(child: AppButton(label: 'Message seller', loading: _busyMessage, leading: AppIcon(AppIcons.message, size: 20, color: p.onAccent), onPressed: _message)),
                              ]),
                            ),
                          ),
                      ]),
                    ),
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts(this.d, this.conditions);
  final ListingDetail d;
  final Map<String, String> conditions;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (d.category != null) ('Category', d.subcategory == null ? d.category! : '${d.category}, ${d.subcategory}'),
      if (d.type == 'product' && d.condition != null) ('Condition', conditions[d.condition] ?? d.condition!),
      if (d.type == 'service' && d.pricingModel != null) ('Pricing', {'fixed': 'Fixed price', 'hourly': 'Per hour', 'daily': 'Per day', 'negotiable': 'Negotiable'}[d.pricingModel] ?? d.pricingModel!),
      if (d.type == 'product' && d.quantity != null) ('Available', '${d.quantity}'),
      if (d.type == 'service' && (d.availability ?? '').isNotEmpty) ('Availability', d.availability!),
      if (d.campus != null) ('Campus', d.campus!),
      ('Posted', timeAgo(d.createdAt)),
    ];
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 104, child: Text(rows[i].$1, style: context.text.bodyMedium?.copyWith(color: p.muted))),
              Expanded(child: Text(rows[i].$2, style: context.text.titleMedium)),
            ]),
          ),
          if (i < rows.length - 1) const Divider(),
        ],
      ]),
    );
  }
}

class _SellerCard extends StatelessWidget {
  const _SellerCard(this.d);
  final ListingDetail d;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Row(children: [
        UserAvatar(name: d.sellerName, path: d.sellerAvatar, size: 56),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.sellerName, style: context.text.titleMedium),
            const SizedBox(height: 2),
            VerifiedBadge(verified: d.sellerVerified),
            if (d.sellerJoined != null) Text('Joined ${shortDate(d.sellerJoined!)}', style: context.text.bodySmall),
          ]),
        ),
        if (d.ratingCount > 0)
          Column(children: [
            Row(children: [AppIcon(AppIcons.star, size: 16, color: Brand.orange, filled: true), const SizedBox(width: 4), Text(d.ratingAvg.toStringAsFixed(1), style: context.text.titleMedium)]),
            Text('${d.ratingCount} reviews', style: context.text.bodySmall),
          ]),
      ]),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
        padding: EdgeInsets.zero,
        children: const [
          AspectRatio(aspectRatio: 1, child: Skeleton(radius: 0)),
          Padding(
            padding: EdgeInsets.all(Space.lg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Skeleton(height: 28, width: 240),
              SizedBox(height: Space.md),
              Skeleton(height: 24, width: 140),
              SizedBox(height: Space.xl),
              Skeleton(height: 120),
            ]),
          ),
        ],
      );
}
