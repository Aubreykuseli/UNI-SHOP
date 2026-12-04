import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/ui/web_back.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';

import '../../core/di/service_locator.dart';
import '../../web/web_layout.dart';
import '../../core/services/action_queue.dart';
import '../../core/services/network_status.dart';
import '../../core/services/presence_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/listing_placeholder.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/image_pipeline.dart';
import '../../core/utils/moderation.dart';
import '../auth/presentation/registration/user_avatar.dart';
import '../deals/deal_card.dart';
import '../home/data/listings_repository.dart';
import '../listings/listing_detail_screen.dart';
import '../listings/report_sheet.dart';
import '../profile/presentation/public_profile_screen.dart';
import 'chat_bubbles.dart';
import 'chat_composer.dart';
import 'chat_delete.dart';
import 'chat_repository.dart';
import 'emoji_panel.dart';
import 'payment_warning.dart';
import 'voice_recorder.dart';
import '../../core/ui/net_image.dart';
import '../../core/ui/app_spinner.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversationId, this.onClosed});
  final String conversationId;

  /// Website messages pane: called after the chat is deleted so the pane can go back to "Select a conversation".
  final VoidCallback? onClosed;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _MediaJob {
  _MediaJob({required this.kind, required this.bytes, required this.ext, required this.mime, this.fileName, this.durationMs});
  final String kind;
  final Uint8List bytes;
  final String ext;
  final String mime;
  final String? fileName;
  final int? durationMs;
}

/// Photos, voice notes and small documents up to this size wait in the offline queue when there is no connection.
const _queueLimit = 1536 * 1024;
const _fileLimit = 10 * 1024 * 1024;

const _docMime = {
  'pdf': 'application/pdf',
  'txt': 'text/plain',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
};

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final _repo = locator<ChatRepository>();
  final _presenceSvc = locator<PresenceService>();
  final _scroll = ScrollController();
  final _input = TextEditingController();
  final _focus = FocusNode();
  final List<ChatMessage> _messages = []; // newest first
  final Map<String, _MediaJob> _jobs = {};
  Conversation? _header;
  RealtimeChannel? _channel;
  RealtimeChannel? _presenceChannel;
  StreamSubscription<void>? _reconnectSub;
  PeerPresence _peer = PeerPresence.unknown;
  bool _loading = true;
  bool _error = false;
  bool _more = true;
  bool _loadingMore = false;
  bool _otherTyping = false;
  bool _otherRecording = false;

  /// Either person blocked the other: the composer is replaced by a notice and nothing can be sent.
  bool _chatBlocked = false;
  bool _emojiOpen = false;
  bool _showJump = false;
  bool _resumed = true;
  bool _subscribedOnce = false;
  bool _syncing = false;
  Timer? _typingTimer;
  Timer? _recordingTimer;
  Timer? _presenceTimer;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  String? _banner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) _loadOlder();
      final show = _scroll.position.pixels > 500;
      if (show != _showJump) setState(() => _showJump = show);
    });
    _focus.addListener(() {
      if (_focus.hasFocus && _emojiOpen) setState(() => _emojiOpen = false);
    });
    _reconnectSub = locator<NetworkStatus>().onReconnect.listen((_) {
      _syncLatest();
      _refreshBlocked();
      final h = _header;
      if (h != null) _refreshPresence(h.otherId);
    });
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reconnectSub?.cancel();
    _typingTimer?.cancel();
    _recordingTimer?.cancel();
    _presenceTimer?.cancel();
    _presenceSvc.sharingNow.removeListener(_onMySharing);
    _releaseSharing?.call();
    if (_channel != null) _repo.leave(_channel!);
    if (_presenceChannel != null) _presenceSvc.stopWatching(_presenceChannel!);
    _scroll.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && _header != null) {
      _syncLatest();
      _refreshPresence(_header!.otherId);
      _refreshBlocked();
    }
  }

  // Loading and syncing ---------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    Conversation? header;
    List<ChatMessage>? page;
    var fromCache = false;
    try {
      header = await _repo.header(widget.conversationId);
      if (header == null) throw const AppException('This conversation is not available.');
      page = await _repo.messages(widget.conversationId);
      _repo.cacheHeader(header);
      _repo.cacheMessages(widget.conversationId, page);
    } catch (e, st) {
      if (isNetworkError(e)) {
        header = _repo.cachedHeader(widget.conversationId);
        page = _repo.cachedMessages(widget.conversationId);
        fromCache = header != null && page != null;
      }
      if (!fromCache) {
        reportError(e, st, where: 'chat_load');
        if (mounted) {
          setState(() {
            _loading = false;
            _error = true;
          });
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _header = header;
      _messages
        ..clear()
        ..addAll(page!);
      _more = page.length >= ChatRepository.pageSize;
      _loading = false;
    });
    _subscribe();
    _watchPresence(header!.otherId);
    if (!fromCache) {
      _afterOpen();
      _refreshBlocked();
    }
  }

  /// Asks the server whether this chat is closed by a block (either way round).
  Future<void> _refreshBlocked() async {
    try {
      final blocked = await _repo.chatBlocked(widget.conversationId);
      if (mounted && blocked != _chatBlocked) setState(() => _chatBlocked = blocked);
    } catch (_) {/* offline: the last known state stays */}
  }

  /// A send that the server refused because of a block: close the chat now and drop the unsent bubble.
  bool _closedByBlock(Object e, [String? messageId]) {
    final blocked = e is PostgrestException && (e.code == '42501' || e.message.toLowerCase().contains('blocked'));
    if (!blocked) return false;
    if (!mounted) return true;
    setState(() {
      _chatBlocked = true;
      if (messageId != null) _messages.removeWhere((m) => m.id == messageId);
    });
    _refreshBlocked();
    return true;
  }

  void _afterOpen() {
    _repo.markRead(widget.conversationId).catchError((_) {});
    _repo.markAllDelivered().catchError((_) {});
  }

  /// Pulls the newest page and merges it in: catches messages that arrived while the connection or app was
  /// asleep, and picks up delivered and read ticks that changed in the meantime.
  Future<void> _syncLatest() async {
    if (_syncing || !mounted || _header == null) return;
    _syncing = true;
    try {
      final fresh = await _repo.messages(widget.conversationId);
      if (!mounted) return;
      var incoming = false;
      setState(() {
        for (final m in fresh) {
          final i = _messages.indexWhere((x) => x.id == m.id);
          if (i >= 0) {
            _messages[i] = m;
          } else {
            _messages.add(m);
            if (m.senderId != _repo.myId) incoming = true;
          }
        }
        _messages.sort((a, b) {
          final c = b.createdAt.compareTo(a.createdAt);
          return c != 0 ? c : b.id.compareTo(a.id);
        });
        // A local bubble that the server already has is no longer pending.
      });
      _repo.cacheMessages(widget.conversationId, _messages);
      if (incoming && _resumed) _repo.markRead(widget.conversationId).catchError((_) {});
      _repo.markAllDelivered().catchError((_) {});
    } catch (_) {/* offline: the next reconnect syncs again */} finally {
      _syncing = false;
    }
  }

  void _subscribe() {
    if (_channel != null) return;
    _channel = _repo.channel(
      widget.conversationId,
      onMessage: (row, event) {
        if (!mounted || row.isEmpty) return;
        if (event == PostgresChangeEvent.delete) {
          // The sender deleted a message: it disappears here at once.
          final id = row['id'] as String?;
          if (id != null) {
            setState(() => _messages.removeWhere((m) => m.id == id));
            _repo.cacheMessages(widget.conversationId, _messages);
          }
          return;
        }
        final msg = ChatMessage.fromMap(row);
        setState(() {
          final i = _messages.indexWhere((m) => m.id == msg.id);
          if (i >= 0) {
            _messages[i] = msg; // status update (delivered, read) or echo of our own send
          } else if (event == PostgresChangeEvent.insert) {
            _messages.insert(0, msg);
            _otherTyping = false;
            _otherRecording = false;
          }
        });
        _repo.cacheMessages(widget.conversationId, _messages);
        if (msg.senderId != _repo.myId && event == PostgresChangeEvent.insert && _resumed) {
          _repo.markRead(widget.conversationId).catchError((_) {});
        }
      },
      onTyping: () {
        if (!mounted) return;
        setState(() {
          _otherTyping = true;
          _otherRecording = false;
        });
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _otherTyping = false);
        });
      },
      onRecording: (on) {
        if (!mounted) return;
        setState(() {
          _otherRecording = on;
          if (on) _otherTyping = false;
        });
        _recordingTimer?.cancel();
        if (on) {
          _recordingTimer = Timer(const Duration(seconds: 8), () {
            if (mounted) setState(() => _otherRecording = false);
          });
        }
      },
      onStatus: (status) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          if (_subscribedOnce) _syncLatest(); // reconnected after a drop: fill the gap
          _subscribedOnce = true;
        }
      },
    );
  }

  String? _presenceOther;
  VoidCallback? _releaseSharing;

  /// My own switch changed (here or on another device): show or hide their status straight away.
  void _onMySharing() {
    final other = _presenceOther;
    if (other == null || !mounted) return;
    if (!_presenceSvc.sharingNow.value) setState(() => _peer = PeerPresence.unknown);
    _refreshPresence(other);
  }

  Future<void> _watchPresence(String otherId) async {
    if (_presenceOther == null) {
      _presenceOther = otherId;
      _releaseSharing = _presenceSvc.watchSharing();
      _presenceSvc.sharingNow.addListener(_onMySharing);
    }
    await _refreshPresence(otherId);
    if (!mounted) return;
    _presenceChannel ??= _presenceSvc.watch(otherId, (p) {
      if (mounted) setState(() => _peer = p);
    });
    // "online" fades to "last seen" by itself when the other phone stops pinging.
    // Every 20 seconds it also asks again, because when they switch their status off the server
    // simply stops sending theirs, and this is how it disappears here.
    _presenceTimer ??= Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      setState(() => _peer = _presenceSvc.refresh(_peer));
      _refreshPresence(otherId);
    });
  }

  Future<void> _refreshPresence(String otherId) async {
    final p = await _presenceSvc.fetch(otherId);
    if (mounted) setState(() => _peer = p);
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

  // Sending -------------------------------------------------------------------------------------

  void _onChanged(String v) {
    final now = DateTime.now();
    if (v.isNotEmpty && _channel != null && now.difference(_lastTypingSent).inSeconds >= 2) {
      _lastTypingSent = now;
      _repo.sendTyping(_channel!);
    }
  }

  void _scrollToLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  /// Text goes through the offline queue with a client id: with no connection the bubble shows one
  /// clock, goes out by itself later, and a retry can never post twice.
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || Moderation.isFlagged(text)) return;
    final id = newUuid();
    final bubble = ChatMessage(id: id, senderId: _repo.myId, body: text, createdAt: DateTime.now(), pending: true);
    setState(() {
      _banner = null;
      _messages.insert(0, bubble);
      _input.clear();
    });
    _scrollToLatest();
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
      if (_closedByBlock(e, id)) return;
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
    if (_jobs.containsKey(m.id)) {
      _dispatchMedia(m.id);
    } else {
      _dispatch(m.id, m.body ?? '');
    }
  }

  Future<void> _sendMedia({required String kind, required Uint8List bytes, required String ext, required String mime, String? fileName, int? durationMs}) async {
    if (bytes.length > _fileLimit) {
      showAppSnack(context, 'That file is too large. The limit is 10 MB.', isError: true);
      return;
    }
    final id = newUuid();
    final bubble = ChatMessage(
      id: id,
      senderId: _repo.myId,
      createdAt: DateTime.now(),
      pending: true,
      kind: kind,
      fileName: fileName,
      fileSize: bytes.length,
      fileMime: mime,
      durationMs: durationMs,
      localBytes: kind == 'image' ? bytes : null,
    );
    _jobs[id] = _MediaJob(kind: kind, bytes: bytes, ext: ext, mime: mime, fileName: fileName, durationMs: durationMs);
    setState(() {
      _banner = null;
      _messages.insert(0, bubble);
    });
    _scrollToLatest();
    await _dispatchMedia(id);
  }

  Future<void> _dispatchMedia(String id) async {
    final job = _jobs[id];
    if (job == null) return;
    try {
      await _repo.sendMedia(
        widget.conversationId,
        id: id,
        kind: job.kind,
        bytes: job.bytes,
        ext: job.ext,
        contentType: job.mime,
        fileName: job.fileName,
        durationMs: job.durationMs,
      );
      _jobs.remove(id);
      if (!mounted) return;
      _mark(id, pending: false, failed: false);
      Future<void>.delayed(const Duration(seconds: 2), _syncLatest); // fallback if the live update is slow
    } catch (e, st) {
      if (!mounted) return;
      if (isNetworkError(e)) {
        if (job.bytes.length <= _queueLimit) {
          await locator<ActionQueue>().enqueue('message_media', {
            'id': id,
            'conversation_id': widget.conversationId,
            'kind': job.kind,
            'b64': base64Encode(job.bytes),
            'ext': job.ext,
            'mime': job.mime,
            'file_name': job.fileName,
            'duration_ms': job.durationMs,
          });
          _jobs.remove(id);
          if (mounted) setState(() => _banner = 'No connection. It will send when you are back online.');
        } else {
          Haptic.error();
          _mark(id, pending: false, failed: true);
          setState(() => _banner = 'No connection. Connect to the internet, then tap the document to send it again.');
        }
      } else {
        Haptic.error();
        if (_closedByBlock(e, id)) return;
        _mark(id, pending: false, failed: true);
        setState(() => _banner = friendlyMessage(e));
        reportError(e, st, where: 'chat_media');
      }
    }
  }

  Future<void> _guard(Future<void> Function() action, String where) async {
    try {
      await action();
    } catch (e, st) {
      Haptic.error();
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: where);
    }
  }

  Future<void> _pickCamera() => _guard(() async {
        final bytes = await ImagePipeline.pick(ImageSource.camera);
        if (bytes != null) {
          final kind = ImageKind.sniff(bytes);
          await _sendMedia(kind: 'image', bytes: bytes, ext: kind.ext, mime: kind.mime);
        }
      }, 'chat_camera');

  Future<void> _pickGallery() => _guard(() async {
        final many = await ImagePipeline.pickChatImages(limit: 5);
        for (final b in many) {
          final kind = ImageKind.sniff(b);
          await _sendMedia(kind: 'image', bytes: b, ext: kind.ext, mime: kind.mime);
        }
      }, 'chat_gallery');

  Future<void> _pickDocument() => _guard(() async {
        final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: _docMime.keys.toList(), withData: true);
        final f = res?.files.single;
        if (f == null) return;
        final bytes = f.bytes;
        if (bytes == null) throw const AppException('We could not read that file. Try another one.');
        final ext = (f.extension ?? '').toLowerCase();
        final mime = _docMime[ext];
        if (mime == null) throw const AppException('That file type is not supported. Send a PDF, Word, Excel, PowerPoint or text file, or a photo.');
        await _sendMedia(kind: 'file', bytes: bytes, ext: ext, mime: mime, fileName: f.name);
      }, 'chat_document');

  Future<void> _sendVoice(RecordedVoice v) =>
      _sendMedia(kind: 'voice', bytes: v.bytes, ext: v.ext, mime: v.mime, fileName: 'Voice message.${v.ext}', durationMs: v.durationMs);

  void _onRecordingChanged(bool on) {
    if (_channel != null) _repo.sendRecording(_channel!, on);
  }

  void _toggleEmoji() {
    if (_emojiOpen) {
      setState(() => _emojiOpen = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _emojiOpen = true);
    }
  }

  Future<void> _copy(ChatMessage m) async {
    final text = m.body;
    if (text == null || text.isEmpty) return;
    Haptic.tap();
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showAppSnack(context, 'Message copied.');
  }

  /// Long press (or right click) on a bubble: copy a text, delete one of my own messages.
  Future<void> _messageMenu(ChatMessage m) async {
    final mine = m.senderId == _repo.myId;
    final canDelete = mine && !m.pending;
    final actions = [
      if (m.isText && (m.body ?? '').isNotEmpty) const MessageAction('copy', 'Copy', AppIcons.copy),
      if (m.failed) const MessageAction('discard', 'Discard unsent message', AppIcons.trash, destructive: true),
      if (canDelete) const MessageAction('delete', 'Delete for everyone', AppIcons.trash, destructive: true),
    ];
    if (actions.isEmpty) return;
    Haptic.tap();
    final choice = await showMessageActions(context, actions);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'copy':
        await _copy(m);
      case 'discard':
        setState(() => _messages.removeWhere((x) => x.id == m.id));
      case 'delete':
        await _deleteMessage(m);
    }
  }

  Future<void> _deleteMessage(ChatMessage m) async {
    final what = switch (m.kind) { 'image' => 'photo', 'voice' => 'voice message', 'file' => 'document', _ => 'message' };
    final ok = await confirmDelete(context, title: 'Delete this $what?', message: 'It will be removed for you and for ${_header?.otherName ?? 'the other person'}. This cannot be undone.');
    if (!ok || !mounted) return;
    final index = _messages.indexWhere((x) => x.id == m.id);
    setState(() => _messages.removeWhere((x) => x.id == m.id));
    try {
      await _repo.deleteMessage(m.id);
      _repo.cacheMessages(widget.conversationId, _messages);
      ChatListEvents.changed.value++; // the list may show a different last message now
      if (mounted) showAppSnack(context, 'Deleted.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.insert(index < 0 ? 0 : index.clamp(0, _messages.length), m)); // put it back
      showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  Future<void> _deleteChat() async {
    final name = _header?.otherName ?? 'this person';
    final ok = await confirmDelete(
      context,
      title: 'Delete this chat?',
      message: 'All messages with $name are removed from your account. $name keeps their copy. If they write again, the chat comes back with only the new messages.',
      action: 'Delete chat',
    );
    if (!ok || !mounted) return;
    try {
      await _repo.deleteChat(widget.conversationId);
      ChatListEvents.changed.value++;
      if (!mounted) return;
      showAppSnack(context, 'Chat deleted.');
      if (WebEmbed.embedded(context) && !Navigator.of(context).canPop()) {
        setState(() {
          _messages.clear();
          _header = null;
        });
        widget.onClosed?.call();
      } else {
        Navigator.of(context).maybePop();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  Future<void> _toggleBlock() async {
    final h = _header!;
    try {
      h.iBlocked ? await _repo.unblock(h.otherId) : await _repo.block(h.otherId);
      final fresh = await _repo.header(widget.conversationId);
      if (mounted) {
        setState(() => _header = fresh);
        _refreshBlocked();
        showAppSnack(context, fresh?.iBlocked == true ? '${h.otherName} is blocked.' : '${h.otherName} is unblocked.');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  // UI ------------------------------------------------------------------------------------------

  String get _statusLine {
    if (_otherTyping) return 'typing...';
    if (_otherRecording) return 'recording audio...';
    return _peer.label();
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = _header;
    final status = _statusLine;
    final live = _otherTyping || _otherRecording || _peer.online;
    return PopScope(
      canPop: !_emojiOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _emojiOpen) setState(() => _emojiOpen = false);
      },
      child: AppScaffold(
        appBar: AppBar(
          titleSpacing: 0,
          automaticallyImplyLeading: false,
          leading: appBarBack(context),
          title: h == null
              ? const SizedBox.shrink()
              : InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: h.otherId))),
                  child: Row(children: [
                    UserAvatar(name: h.otherName, path: h.otherAvatar, size: 38),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Row(children: [
                          Flexible(child: Text(h.otherName, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium?.copyWith(height: 1.15))),
                          if (h.otherVerified) ...[const SizedBox(width: Space.xs), AppIcon(AppIcons.shieldCheck, size: 16, color: p.success)],
                        ]),
                        if (status.isNotEmpty)
                          Semantics(
                            liveRegion: _otherTyping || _otherRecording,
                            child: Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: live ? p.link : p.muted, fontWeight: live ? FontWeight.w700 : FontWeight.w500)),
                          ),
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
                  if (v == 'delete_chat') _deleteChat();
                  if (v == 'report') showReportSheet(context, targetType: 'user', targetId: h.otherId, title: 'Report ${h.otherName}');
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'block', child: Text(h.iBlocked ? 'Unblock' : 'Block')),
                  const PopupMenuItem(value: 'report', child: Text('Report')),
                  const PopupMenuItem(value: 'delete_chat', child: Text('Delete chat')),
                ],
              ),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: AppSpinner())
              : _error
                  ? StateMessage.loadFailed(what: 'this chat', onRetry: _load)
                  : Column(children: [
                      if (h!.listingTitle != null) _ItemCard(h),
                      DealCard(conversationId: widget.conversationId, myId: _repo.myId, otherName: h.otherName),
                      if (_messages.any((m) => mentionsAdvancePayment(m.body))) const PaymentWarningBanner(),
                      Expanded(
                        child: Stack(children: [
                          _messages.isEmpty
                              ? SingleChildScrollView(
                                  child: Column(children: [
                                    const SizedBox(height: Space.xl),
                                    const StateMessage(icon: AppIcons.message, title: 'Say hello', message: 'Ask about the item, agree a price and pick a meeting spot on campus.'),
                                    if (_otherTyping) const Padding(padding: EdgeInsets.symmetric(horizontal: Space.lg), child: TypingBubble()),
                                  ]),
                                )
                              : ListView.builder(
                                  controller: _scroll,
                                  reverse: true,
                                  padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                                  itemCount: _messages.length + 1 + (_otherTyping ? 1 : 0),
                                  itemBuilder: (_, rawIndex) {
                                    // The list is reversed, so index 0 is the bottom: the typing bubble sits there while the
                                    // other person types, and every message index moves up by one.
                                    if (_otherTyping && rawIndex == 0) return const TypingBubble();
                                    final i = _otherTyping ? rawIndex - 1 : rawIndex;
                                    if (i >= _messages.length) {
                                      // The oldest end of the thread: a spinner while older messages load.
                                      if (_more) return const Padding(padding: EdgeInsets.all(Space.md), child: Center(child: AppSpinner(size: 24)));
                                      return const SizedBox(height: Space.sm);
                                    }
                                    final m = _messages[i];
                                    final newer = i > 0 ? _messages[i - 1] : null;
                                    final older = i + 1 < _messages.length ? _messages[i + 1] : null;
                                    final mine = m.senderId == _repo.myId;
                                    return Column(children: [
                                      if (older == null || !_sameDay(older.createdAt, m.createdAt)) DayChip(m.createdAt),
                                      MessageBubble(
                                        message: m,
                                        mine: mine,
                                        tightBelow: newer != null && newer.senderId == m.senderId && _sameDay(newer.createdAt, m.createdAt),
                                        repo: _repo,
                                        onRetry: m.failed ? () => _retry(m) : null,
                                        onLongPress: () => _messageMenu(m),
                                      ),
                                    ]);
                                  },
                                ),
                          if (_showJump)
                            Positioned(
                              right: Space.lg,
                              bottom: Space.md,
                              child: FloatingActionButton.small(
                                heroTag: null,
                                tooltip: 'Jump to latest message',
                                elevation: 0,
                                backgroundColor: p.surface,
                                foregroundColor: p.ink,
                                shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: BorderSide(color: p.border)),
                                onPressed: _scrollToLatest,
                                child: AppIcon(AppIcons.arrowDown, color: p.ink),
                              ),
                            ),
                        ]),
                      ),
                      if (_banner != null) Padding(padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm), child: InlineNotice(_banner!)),
                      if (h.iBlocked)
                        Padding(
                          padding: const EdgeInsets.all(Space.lg),
                          child: Row(children: [
                            Expanded(child: Text('You blocked ${h.otherName}. You cannot message each other.', style: context.text.bodyMedium)),
                            TextButton(onPressed: _toggleBlock, child: const Text('Unblock')),
                          ]),
                        )
                      else if (_chatBlocked)
                        Padding(
                          padding: const EdgeInsets.all(Space.lg),
                          child: Semantics(
                            liveRegion: true,
                            child: Text('You can no longer send messages to ${h.otherName}.', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                          ),
                        )
                      else ...[
                        ChatComposer(
                          controller: _input,
                          focusNode: _focus,
                          emojiOpen: _emojiOpen,
                          onToggleEmoji: _toggleEmoji,
                          onTextChanged: _onChanged,
                          onSend: _send,
                          onCamera: _pickCamera,
                          onGallery: _pickGallery,
                          onDocument: _pickDocument,
                          onVoice: _sendVoice,
                          onRecordingChanged: _onRecordingChanged,
                        ),
                        if (_emojiOpen) EmojiPanel(controller: _input, onChanged: _onChanged),
                      ],
                    ]),
        ),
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
                    : NetImage(imageUrl: repo.imageUrl(h.listingImage!), fit: BoxFit.cover, errorWidget: (_, __, ___) => const ListingImagePlaceholder()),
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

