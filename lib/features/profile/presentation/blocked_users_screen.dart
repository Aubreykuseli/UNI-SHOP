import 'package:flutter/material.dart';
import '../../../core/ui/web_back.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_scaffold.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/state_message.dart';
import '../../../core/utils/errors.dart';
import '../../auth/data/models.dart';
import '../../auth/data/profile_repository.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../chat/chat_repository.dart';
import 'public_profile_screen.dart';

/// Everyone I have blocked, with search and an Unblock button on each row.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final _profiles = locator<ProfileRepository>();
  List<BlockedUser> _all = const [];
  final Set<String> _working = {};
  String _query = '';
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final list = await _profiles.blockedUsers();
      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'blocked_users_load');
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  Future<void> _unblock(BlockedUser u) async {
    setState(() => _working.add(u.userId));
    try {
      await locator<ChatRepository>().unblock(u.userId);
      if (!mounted) return;
      Haptic.success();
      setState(() => _all = _all.where((x) => x.userId != u.userId).toList());
      showAppSnack(context, '${u.name} is unblocked.');
    } catch (e, st) {
      reportError(e, st, where: 'unblock');
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _working.remove(u.userId));
    }
  }

  List<BlockedUser> get _shown {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all.where((u) => '${u.name} ${u.username ?? ''}'.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = _shown;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Blocked users', style: context.text.titleLarge),
        automaticallyImplyLeading: false,
        leading: appBarBackTo(context, label: 'Back to profile', onPressed: () => Navigator.of(context).pop()),
      ),
      body: SafeArea(
        child: _loading
            ? const Padding(padding: EdgeInsets.all(Space.lg), child: Column(children: [Skeleton(height: 56), SizedBox(height: Space.md), Skeleton(height: 64), SizedBox(height: Space.md), Skeleton(height: 64)]))
            : _error
                ? StateMessage.loadFailed(what: 'blocked users', onRetry: _load)
                : ContentWidth(
                    maxWidth: 560,
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      if (_all.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.sm),
                          child: TextField(
                            onChanged: (v) => setState(() => _query = v),
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Search blocked users',
                              prefixIcon: Padding(padding: const EdgeInsets.all(Space.md + 2), child: AppIcon(AppIcons.search, size: 20, color: p.muted)),
                            ),
                          ),
                        ),
                      Expanded(
                        child: _all.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(Space.xl),
                                  child: Text('You have not blocked anyone.', textAlign: TextAlign.center, style: context.text.bodyLarge?.copyWith(color: p.muted)),
                                ),
                              )
                            : shown.isEmpty
                                ? Center(child: Text('No matches. Try another search.', style: context.text.bodyMedium))
                                : RefreshIndicator(
                                    onRefresh: _load,
                                    child: ListView.separated(
                                      physics: const AlwaysScrollableScrollPhysics(),
                                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                      itemCount: shown.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (_, i) {
                                        final u = shown[i];
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                                          child: Row(children: [
                                            Expanded(
                                              child: InkWell(
                                                borderRadius: Radii.rSm,
                                                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: u.userId))).then((_) => _load()),
                                                child: Row(children: [
                                                  UserAvatar(name: u.name, path: u.avatarPath, size: 44),
                                                  const SizedBox(width: Space.md),
                                                  Expanded(
                                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                                      Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                                                      if (u.username != null) Text('@${u.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: p.muted)),
                                                    ]),
                                                  ),
                                                ]),
                                              ),
                                            ),
                                            const SizedBox(width: Space.md),
                                            AppButton(
                                              label: 'Unblock',
                                              variant: AppButtonVariant.outlined,
                                              expand: false,
                                              compact: true,
                                              loading: _working.contains(u.userId),
                                              onPressed: () => _unblock(u),
                                            ),
                                          ]),
                                        );
                                      },
                                    ),
                                  ),
                      ),
                    ]),
                  ),
      ),
    );
  }
}
