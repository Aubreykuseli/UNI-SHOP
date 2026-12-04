import 'package:flutter/material.dart';
import '../../core/ui/web_back.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/action_queue.dart';
import '../../core/services/offline_cache.dart';
import '../../core/navigation/app_navigator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import 'badge_controller.dart';
import '../home/presentation/top_bar_actions.dart';
import 'notification_prefs_screen.dart';
import 'notifications_repository.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/ui/app_spinner.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _repo = locator<NotificationsRepository>();
  final _badges = locator<BadgeController>();
  final _scroll = ScrollController();
  final List<AppNotification> _items = [];
  bool _loading = true;
  bool _error = false;
  bool _more = true;
  bool _loadingMore = false;
  int _lastTick = 0;

  @override
  void initState() {
    super.initState();
    _lastTick = _badges.notificationTick;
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
    if (_badges.notificationTick != _lastTick) {
      _lastTick = _badges.notificationTick;
      _load(silent: true);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => (_loading = true, _error = false));
    final cache = locator<OfflineCache>();
    final key = cache.userKey('notifications');
    try {
      final page = await _repo.page();
      cache.put(key, [for (final n in page) n.toMap()]);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page);
        _more = page.length >= NotificationsRepository.pageSize;
        _loading = false;
      });
    } catch (e, st) {
      final saved = cache.list(key);
      if (saved != null && mounted) {
        setState(() {
          _items
            ..clear()
            ..addAll(saved.map(AppNotification.fromMap));
          _more = false;
          _loading = false;
        });
        return;
      }
      reportError(e, st, where: 'notifications_load');
      if (mounted && !silent) setState(() => (_loading = false, _error = true));
    }
  }

  Future<void> _loadMore() async {
    if (!_more || _loadingMore || _items.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.page(before: _items.last.createdAt);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _more = page.length >= NotificationsRepository.pageSize;
      });
    } catch (_) {/* retry on next scroll */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(AppNotification n) async {
    if (!n.read) {
      await locator<ActionQueue>().run('notif_read', {'id': n.id}).catchError((_) => false);
      _badges.refresh();
      final i = _items.indexWhere((x) => x.id == n.id);
      if (i >= 0 && mounted) {
        setState(() => _items[i] = AppNotification(id: n.id, type: n.type, title: n.title, body: n.body, data: n.data, createdAt: n.createdAt, read: true));
      }
    }
    AppNavigator.open(n.data);
  }

  Future<void> _markAll() async {
    try {
      await locator<ActionQueue>().run('notif_read_all', {});
      await _load(silent: true);
      _badges.refresh();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  String _icon(AppNotification n) => switch (n.data['kind']) {
        'recommendation' => AppIcons.heart,
        'save' => AppIcons.bookmark,
        'review' => AppIcons.star,
        _ => _typeIcon(n.type),
      };

  String _typeIcon(String type) => switch (type) {
        'message' => AppIcons.message,
        'billing' || 'reminder' => AppIcons.card,
        'verification' => AppIcons.shieldCheck,
        _ => AppIcons.bell,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasUnread = _items.any((n) => !n.read);
    return AppScaffold(
      appBar: AppBar(
        title: Text('Alerts', style: context.text.titleLarge),
        centerTitle: false,
        // A tab has nothing to go back to; opened from a menu or a tapped alert it does.
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop() ? appBarBack(context) : null,
        actions: [
          if (hasUnread) IconButton(tooltip: 'Mark all read', onPressed: _markAll, icon: AppIcon(AppIcons.check, color: p.ink)),
          IconButton(
            tooltip: 'Alert settings',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificationPrefsScreen())),
            icon: AppIcon(AppIcons.settings, color: p.ink),
          ),
          if (!Navigator.of(context).canPop()) const TopBarActions(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          Haptic.tap();
          await _load(silent: true);
        },
        child: _loading
            ? ListView(children: List.generate(6, (_) => const Padding(padding: EdgeInsets.all(Space.lg), child: Skeleton(height: 56))))
            : _error
                ? ScrollableCenter(child: StateMessage.loadFailed(what: 'alerts', onRetry: _load))
                : _items.isEmpty
                    ? ScrollableCenter(child: StateMessage(icon: AppIcons.bell, title: 'You are all caught up', message: 'Recommendations, saves, reviews, payments and verification updates will show up here.'))
                    : ListView.separated(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _items.length + (_loadingMore ? 1 : 0),
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (_, i) {
                          if (i >= _items.length) return const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: AppSpinner()));
                          final n = _items[i];
                          return Dismissible(
                            key: ValueKey(n.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: Space.xl),
                              color: p.surfaceAlt,
                              child: AppIcon(AppIcons.trash, color: p.error),
                            ),
                            onDismissed: (_) {
                              setState(() => _items.removeAt(i));
                              _repo.delete(n.id).catchError((_) {});
                              _badges.refresh();
                            },
                            child: Semantics(
                              button: true,
                              label: '${n.read ? '' : 'Unread. '}${n.title}. ${n.body ?? ''}',
                              excludeSemantics: true,
                              child: InkWell(
                                onTap: () {
                                  Haptic.tap();
                                  _open(n);
                                },
                                child: Container(
                                  color: n.read ? null : p.surfaceAlt,
                                  padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md + 2),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        height: 40,
                                        width: 40,
                                        decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
                                        alignment: Alignment.center,
                                        child: AppIcon(_icon(n), size: 20, color: p.primary),
                                      ),
                                      const SizedBox(width: Space.md),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(children: [
                                              Expanded(child: Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium)),
                                              Text(timeAgo(n.createdAt), style: context.text.bodySmall),
                                            ]),
                                            if ((n.body ?? '').isNotEmpty) Text(n.body!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium?.copyWith(color: p.muted)),
                                          ],
                                        ),
                                      ),
                                      if (!n.read)
                                        Padding(
                                          padding: const EdgeInsets.only(left: Space.sm, top: 6),
                                          child: Container(height: 10, width: 10, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle)),
                                        ),
                                    ],
                                  ),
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
