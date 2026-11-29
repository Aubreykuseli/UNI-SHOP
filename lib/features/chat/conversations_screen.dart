import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/offline_cache.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/ui/verified_badge.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../auth/presentation/registration/user_avatar.dart';
import '../notifications/badge_controller.dart';
import '../home/presentation/top_bar_actions.dart';
import 'chat_repository.dart';
import 'chat_screen.dart';
import '../../core/ui/app_scaffold.dart';

/// The Messages tab.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _repo = locator<ChatRepository>();
  final _badges = locator<BadgeController>();
  final _scroll = ScrollController();
  final List<Conversation> _items = [];
  bool _loading = true;
  bool _error = false;
  bool _more = true;
  bool _loadingMore = false;
  bool _offline = false;
  int _lastTick = 0;

  @override
  void initState() {
    super.initState();
    _lastTick = _badges.messageTick;
    _badges.addListener(_onBadge);
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    _load();
  }

  @override
  void dispose() {
    _badges.removeListener(_onBadge);
    _scroll.dispose();
    super.dispose();
  }

  void _onBadge() {
    if (_badges.messageTick != _lastTick) {
      _lastTick = _badges.messageTick;
      _load(silent: true);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    final cache = locator<OfflineCache>();
    final key = cache.userKey('conversations');
    try {
      final page = await _repo.conversations();
      cache.put(key, [for (final c in page) c.toMap()]);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page);
        _more = page.length >= ChatRepository.pageSize;
        _loading = false;
        _offline = false;
      });
    } catch (e, st) {
      final saved = cache.list(key);
      if (saved != null && mounted) {
        setState(() {
          _items
            ..clear()
            ..addAll(saved.map(Conversation.fromRpc));
          _more = false;
          _loading = false;
          _offline = true;
        });
        return;
      }
      reportError(e, st, where: 'conversations_load');
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (!_more || _loadingMore || _items.isEmpty || _items.last.lastMessageAt == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.conversations(after: _items.last.lastMessageAt);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _more = page.length >= ChatRepository.pageSize;
      });
    } catch (_) {/* retry on next scroll */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(title: Text('Messages', style: context.text.titleLarge), centerTitle: false, actions: const [TopBarActions()]),
      body: RefreshIndicator(
        onRefresh: () async {
          Haptic.tap();
          await _load(silent: true);
        },
        child: _loading
            ? ListView(children: List.generate(6, (_) => const Padding(padding: EdgeInsets.all(Space.lg), child: Skeleton(height: 60))))
            : _error
                ? ScrollableCenter(child: StateMessage.loadFailed(what: 'messages', onRetry: _load))
                : _items.isEmpty
                    ? ScrollableCenter(child: StateMessage(icon: AppIcons.message, title: 'No conversations yet', message: 'Open a listing and tap Message to start talking to the seller.'))
                    : ListView.separated(
                        controller: _scroll,
                        // A short notice sits above the list when the saved copy is shown.
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _items.length + (_loadingMore ? 1 : 0) + (_offline ? 1 : 0),
                        separatorBuilder: (_, __) => const Divider(indent: 80),
                        itemBuilder: (_, raw) {
                          if (_offline && raw == 0) {
                            return const Padding(padding: EdgeInsets.all(Space.md), child: InlineNotice('You are offline. Showing saved conversations.', isError: false));
                          }
                          final i = _offline ? raw - 1 : raw;
                          if (i >= _items.length) return const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: CircularProgressIndicator(strokeWidth: 2.6)));
                          final c = _items[i];
                          final mine = c.lastSenderId == _repo.myId;
                          return Semantics(
                            button: true,
                            label: '${c.otherName}${c.otherVerified ? ', verified' : ''}. ${c.unread > 0 ? '${c.unread} unread. ' : ''}${c.lastPreview ?? ''}',
                            excludeSemantics: true,
                            child: InkWell(
                              onTap: () async {
                                Haptic.tap();
                                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(conversationId: c.id)));
                                _load(silent: true);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                                child: Row(
                                  children: [
                                    UserAvatar(name: c.otherName, path: c.otherAvatar, size: 52),
                                    const SizedBox(width: Space.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            Expanded(
                                              child: Row(children: [
                                                Flexible(child: Text(c.otherName, maxLines: 2, overflow: TextOverflow.ellipsis, softWrap: true, style: context.text.titleMedium)),
                                                const SizedBox(width: Space.sm),
                                                VerifiedBadge(verified: c.otherVerified, compact: true),
                                              ]),
                                            ),
                                            if (c.lastMessageAt != null) ...[const SizedBox(width: Space.sm), Text(timeAgo(c.lastMessageAt!), style: context.text.bodySmall)],
                                          ]),
                                          if (c.listingTitle != null) Text(c.listingTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: p.link)),
                                          Row(children: [
                                            Expanded(
                                              child: Text('${mine ? 'You: ' : ''}${c.lastPreview ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                                  style: context.text.bodyMedium?.copyWith(color: c.unread > 0 ? p.ink : p.muted, fontWeight: c.unread > 0 ? FontWeight.w800 : FontWeight.w500)),
                                            ),
                                            if (c.unread > 0)
                                              Container(
                                                margin: const EdgeInsets.only(left: Space.sm),
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(10)),
                                                child: Text(formatCount(c.unread), style: context.text.labelMedium?.copyWith(color: p.onAccent)),
                                              ),
                                          ]),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}
