import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/action_queue.dart';
import '../../core/utils/ids.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/state_message.dart';
import '../../core/ui/verified_badge.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/image_pipeline.dart';
import '../../core/utils/moderation.dart';
import '../auth/presentation/registration/user_avatar.dart';
import '../home/data/listings_repository.dart';
import '../listings/listing_detail_screen.dart';
import '../deals/deal_card.dart';
import '../listings/report_sheet.dart';
import 'payment_warning.dart';
import '../profile/presentation/public_profile_screen.dart';
import 'chat_repository.dart';
import '../../core/ui/listing_placeholder.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _repo = locator<ChatRepository>();
  final _scroll = ScrollController();
  final _input = TextEditingController();
  final List<ChatMessage> _messages = []; // newest first
  Conversation? _header;
  RealtimeChannel? _channel;
  bool _loading = true;
  bool _error = false;
  bool _more = true;
  bool _loadingMore = false;
  bool _sending = false;
  bool _flagged = false;
  bool _otherTyping = false;
  Timer? _typingTimer;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  String? _banner;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) _loadOlder();
    });
    _load();
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    if (_channel != null) _repo.leave(_channel!);
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final header = await _repo.header(widget.conversationId);
      if (header == null) throw const AppException('This conversation is not available.');
      final page = await _repo.messages(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _header = header;
        _messages
          ..clear()
          ..addAll(page);
        _more = page.length >= ChatRepository.pageSize;
        _loading = false;
      });
      _subscribe();
      _repo.markRead(widget.conversationId).catchError((_) {});
    } catch (e, st) {
      reportError(e, st, where: 'chat_load');
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  void _subscribe() {
    if (_channel != null) return;
    _channel = _repo.channel(
      widget.conversationId,
      onMessage: (row, event) {
        if (!mounted || row.isEmpty) return;
        final msg = ChatMessage.fromMap(row);
        setState(() {
          final i = _messages.indexWhere((m) => m.id == msg.id);
          if (i >= 0) {
            _messages[i] = msg; // status update (delivered, read) or echo of our own send
          } else if (event == PostgresChangeEvent.insert) {
            _messages.insert(0, msg);
            _otherTyping = false;
          }
        });
        if (msg.senderId != _repo.myId && event == PostgresChangeEvent.insert) {
          _repo.markRead(widget.conversationId).catchError((_) {});
        }
      },
      onTyping: () {
        if (!mounted) return;
        setState(() => _otherTyping = true);
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _otherTyping = false);
        });
      },
    );
  }

  Future<void> _loadOlder() async {
    if (!_more || _loadingMore || _messages.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.messages(widget.conversationId, before: _messages.last);
      if (!mounted) return;
      setState(() {
        _messages.addAll(page);
        _more = page.length >= ChatRepository.pageSize;
      });
    } catch (_) {/* retry on next scroll */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onChanged(String v) {
    final flagged = Moderation.isFlagged(v);
    if (flagged != _flagged) setState(() => _flagged = flagged);
    final now = DateTime.now();
    if (v.isNotEmpty && _channel != null && now.difference(_lastTypingSent).inSeconds >= 2) {
      _lastTypingSent = now;
      _repo.sendTyping(_channel!);
    }
  }

  /// Messages go through the offline queue with a client id: if there is no connection the
  /// bubble shows "Sending" and goes out by itself later, and a retry can never post twice.
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _flagged) return;
    final id = newUuid();
    final bubble = ChatMessage(id: id, senderId: _repo.myId, body: text, createdAt: DateTime.now(), pending: true);
    setState(() {
      _banner = null;
      _messages.insert(0, bubble);
      _input.clear();
    });
    await _dispatch(id, text);
  }

  Future<void> _dispatch(String id, String text) async {
    try {
      final sentNow = await locator<ActionQueue>().run('message', {'conversation_id': widget.conversationId, 'id': id, 'body': text});
      if (!mounted) return;
      if (sentNow) {
        _mark(id, pending: false, failed: false);
      } else {
        setState(() => _banner = 'No connection. Your message will send when you are back online.');
      }
    } catch (e, st) {
      Haptic.error();
      if (!mounted) return;
      _mark(id, pending: false, failed: true);
      setState(() => _banner = friendlyMessage(e));
      reportError(e, st, where: 'chat_send');
    }
  }

  void _mark(String id, {required bool pending, required bool failed}) {
    final i = _messages.indexWhere((m) => m.id == id);
    if (i >= 0) setState(() => _messages[i] = _messages[i].copyWith(pending: pending, failed: failed));
  }

  void _retry(ChatMessage m) {
    _mark(m.id, pending: true, failed: false);
    _dispatch(m.id, m.body ?? '');
  }

  Future<void> _attach() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: AppIcon(AppIcons.camera, color: c.palette.ink), title: Text('Take a photo', style: c.text.titleMedium), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: AppIcon(AppIcons.image, color: c.palette.ink), title: Text('Choose from gallery', style: c.text.titleMedium), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    setState(() {
      _sending = true;
      _banner = null;
    });
    try {
      final bytes = await ImagePipeline.pick(source, maxEdge: 1280, targetBytes: 200 * 1024);
      if (bytes == null) return;
      final path = await _repo.uploadImage(widget.conversationId, bytes);
      final msg = await _repo.send(widget.conversationId, imagePath: path);
      if (mounted) setState(() => _messages.insert(0, msg));
    } catch (e, st) {
      Haptic.error();
      if (mounted) setState(() => _banner = friendlyMessage(e));
      reportError(e, st, where: 'chat_image');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleBlock() async {
    final h = _header!;
    try {
      h.iBlocked ? await _repo.unblock(h.otherId) : await _repo.block(h.otherId);
      final fresh = await _repo.header(widget.conversationId);
      if (mounted) {
        setState(() => _header = fresh);
        showAppSnack(context, fresh?.iBlocked == true ? '${h.otherName} is blocked.' : '${h.otherName} is unblocked.');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = _header;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
        title: h == null
            ? const SizedBox.shrink()
            : InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: h.otherId))),
                child: Row(children: [
                UserAvatar(name: h.otherName, path: h.otherAvatar, size: 38),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.otherName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                    _otherTyping
                        ? Text('typing...', style: context.text.bodySmall?.copyWith(color: p.link, fontWeight: FontWeight.w700))
                        : VerifiedBadge(verified: h.otherVerified),
                  ]),
                ),
              ]),
              ),
        actions: [
          if (h != null)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: AppIcon(AppIcons.more, color: p.ink),
              onSelected: (v) {
                if (v == 'block') _toggleBlock();
                if (v == 'report') showReportSheet(context, targetType: 'user', targetId: h.otherId, title: 'Report ${h.otherName}');
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'block', child: Text(h.iBlocked ? 'Unblock' : 'Block')),
                const PopupMenuItem(value: 'report', child: Text('Report')),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error
                ? StateMessage(icon: AppIcons.wifiOff, title: 'Could not open this chat', message: 'Check your connection and try again.', actionLabel: 'Try again', onAction: _load)
                : Column(children: [
                    if (h!.listingTitle != null) _ItemCard(h),
                    DealCard(conversationId: widget.conversationId, myId: _repo.myId, otherName: h.otherName),
                    if (_messages.any((m) => mentionsAdvancePayment(m.body))) const PaymentWarningBanner(),
                    Expanded(
                      child: _messages.isEmpty
                          ? const StateMessage(icon: AppIcons.message, title: 'Say hello', message: 'Ask about the item, agree a price and pick a meeting spot on campus.')
                          : ListView.builder(
                              controller: _scroll,
                              reverse: true,
                              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                              itemCount: _messages.length + (_loadingMore ? 1 : 0),
                              itemBuilder: (_, i) {
                                if (i >= _messages.length) return const Padding(padding: EdgeInsets.all(Space.md), child: Center(child: CircularProgressIndicator(strokeWidth: 2.6)));
                                final m = _messages[i];
                                final newer = i > 0 ? _messages[i - 1] : null;
                                final isLastMine = m.senderId == _repo.myId && !_messages.take(i).any((x) => x.senderId == _repo.myId);
                                return _Bubble(
                                  message: m,
                                  mine: m.senderId == _repo.myId,
                                  showStatus: isLastMine,
                                  showDay: i == _messages.length - 1 || _messages[i + 1].createdAt.day != m.createdAt.day,
                                  tightBelow: newer != null && newer.senderId == m.senderId,
                                  repo: _repo,
                                  onRetry: m.failed ? () => _retry(m) : null,
                                );
                              },
                            ),
                    ),
                    if (_banner != null) Padding(padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm), child: InlineNotice(_banner!)),
                    if (h.iBlocked)
                      Padding(
                        padding: const EdgeInsets.all(Space.lg),
                        child: Row(children: [
                          Expanded(child: Text('You blocked ${h.otherName}.', style: context.text.bodyMedium)),
                          TextButton(onPressed: _toggleBlock, child: const Text('Unblock')),
                        ]),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                        padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, Space.sm),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (_flagged) Padding(padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm), child: Align(alignment: Alignment.centerLeft, child: Text(Moderation.message, style: context.text.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700)))),
                          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            IconButton(tooltip: 'Attach a photo', onPressed: _sending ? null : _attach, icon: AppIcon(AppIcons.image, color: p.ink)),
                            Expanded(
                              child: TextField(
                                controller: _input,
                                minLines: 1,
                                maxLines: 4,
                                maxLength: 2000,
                                textCapitalization: TextCapitalization.sentences,
                                onChanged: _onChanged,
                                decoration: const InputDecoration(hintText: 'Message', counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: Space.lg, vertical: 12)),
                              ),
                            ),
                            const SizedBox(width: Space.xs),
                            IconButton.filled(
                              tooltip: 'Send',
                              style: IconButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, disabledBackgroundColor: p.border),
                              onPressed: (_flagged || _input.text.trim().isEmpty) ? null : () { Haptic.tap(); _send(); },
                              icon: AppIcon(AppIcons.send, color: p.onAccent),
                            ),
                          ]),
                        ]),
                      ),
                  ]),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard(this.h);
  final Conversation h;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ListingsRepository>();
    return Semantics(
      button: h.listingId != null,
      label: 'Item: ${h.listingTitle}',
      child: InkWell(
        onTap: h.listingId == null
            ? null
            : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingDetailScreen(listingId: h.listingId!))),
        child: Container(
          margin: const EdgeInsets.all(Space.md),
          padding: const EdgeInsets.all(Space.sm),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
          child: Row(children: [
            ClipRRect(
              borderRadius: Radii.rSm,
              child: SizedBox(
                width: 52,
                height: 52,
                child: h.listingImage == null
                    ? const ListingImagePlaceholder()
                    : CachedNetworkImage(imageUrl: repo.imageUrl(h.listingImage!), fit: BoxFit.cover, errorWidget: (_, __, ___) => const ListingImagePlaceholder()),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.listingTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                if (h.listingPrice != null) Text(formatMwk(h.listingPrice!), style: context.text.labelLarge?.copyWith(color: p.link)),
              ]),
            ),
            if (h.listingId != null) AppIcon(AppIcons.chevronRight, color: p.muted),
          ]),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, required this.showStatus, required this.showDay, required this.tightBelow, required this.repo, this.onRetry});

  final ChatMessage message;
  final bool mine;
  final bool showStatus;
  final bool showDay;
  final bool tightBelow;
  final ChatRepository repo;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = mine ? p.primary : p.surfaceAlt;
    final fg = mine ? p.onPrimary : p.ink;
    final status = message.failed ? 'Not sent. Tap to retry' : message.pending ? 'Sending' : message.readAt != null ? 'Read' : message.deliveredAt != null ? 'Delivered' : 'Sent';
    return Column(
      children: [
        if (showDay) Padding(padding: const EdgeInsets.symmetric(vertical: Space.md), child: Text(shortDate(message.createdAt), style: context.text.bodySmall)),
        Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onTap: onRetry,
            child: Padding(
            padding: EdgeInsets.only(top: tightBelow ? 2 : Space.sm),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
              child: Column(
                crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: message.imagePath != null ? const EdgeInsets.all(4) : const EdgeInsets.symmetric(horizontal: Space.md + 2, vertical: Space.sm + 2),
                    decoration: BoxDecoration(color: bg, borderRadius: Radii.rLg),
                    child: message.imagePath != null
                        ? _ImageBubble(path: message.imagePath!, repo: repo)
                        : Text(message.body ?? '', style: context.text.bodyLarge?.copyWith(color: fg)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(clockTime(message.createdAt), style: context.text.bodySmall?.copyWith(fontSize: 11)),
                      if (mine && (showStatus || message.pending || message.failed)) ...[
                        const SizedBox(width: 6),
                        AppIcon(message.failed ? AppIcons.alert : message.pending ? AppIcons.clock : (message.deliveredAt != null || message.readAt != null ? AppIcons.checkCheck : AppIcons.check), size: 13, color: message.failed ? p.error : message.readAt != null ? p.success : p.muted),
                        const SizedBox(width: 2),
                        Text(status, style: context.text.bodySmall?.copyWith(fontSize: 11)),
                      ],
                    ]),
                  ),
                ],
              ),
            ),
          ),
          ),
        ),
      ],
    );
  }
}

class _ImageBubble extends StatelessWidget {
  const _ImageBubble({required this.path, required this.repo});
  final String path;
  final ChatRepository repo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FutureBuilder<String?>(
      future: repo.signedUrl(path),
      builder: (context, snap) {
        final url = snap.data;
        return ClipRRect(
          borderRadius: Radii.rMd,
          child: SizedBox(
            width: 220,
            height: 220,
            child: url == null
                ? Container(color: p.border, alignment: Alignment.center, child: snap.connectionState == ConnectionState.done ? AppIcon(AppIcons.image, color: p.muted) : const CircularProgressIndicator(strokeWidth: 2.4))
                : GestureDetector(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        backgroundColor: Colors.black,
                        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, leading: IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const AppIcon(AppIcons.x, color: Colors.white))),
                        body: Center(child: InteractiveViewer(child: CachedNetworkImage(imageUrl: url))),
                      ),
                    )),
                    child: CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, placeholder: (_, __) => Container(color: p.border), errorWidget: (_, __, ___) => Container(color: p.border)),
                  ),
          ),
        );
      },
    );
  }
}
