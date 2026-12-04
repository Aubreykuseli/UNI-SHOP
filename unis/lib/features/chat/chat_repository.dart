import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/chat_media.dart';
import '../../core/services/offline_cache.dart';

class Conversation {
  const Conversation({
    required this.id,
    this.listingId,
    this.listingTitle,
    this.listingImage,
    this.listingPrice,
    required this.otherId,
    required this.otherName,
    this.otherAvatar,
    required this.otherVerified,
    this.lastMessageAt,
    this.lastPreview,
    this.lastSenderId,
    this.unread = 0,
    this.iBlocked = false,
  });

  final String id;
  final String? listingId;
  final String? listingTitle;
  final String? listingImage;
  final num? listingPrice;
  final String otherId;
  final String otherName;
  final String? otherAvatar;
  final bool otherVerified;
  final DateTime? lastMessageAt;
  final String? lastPreview;
  final String? lastSenderId;
  final int unread;
  final bool iBlocked;

  Map<String, dynamic> toMap() => {
        'id': id, 'listing_id': listingId, 'listing_title': listingTitle, 'listing_image': listingImage,
        'listing_price': listingPrice, 'other_id': otherId, 'other_name': otherName, 'other_avatar': otherAvatar,
        'other_verified': otherVerified, 'last_message_at': lastMessageAt?.toUtc().toIso8601String(),
        'last_message_preview': lastPreview, 'last_sender_id': lastSenderId, 'unread_count': unread, 'i_blocked': iBlocked,
      };

  factory Conversation.fromRpc(Map<String, dynamic> m) => Conversation(
        id: m['id'] as String,
        listingId: m['listing_id'] as String?,
        listingTitle: m['listing_title'] as String?,
        listingImage: m['listing_image'] as String?,
        listingPrice: m['listing_price'] as num?,
        otherId: m['other_id'] as String,
        otherName: (m['other_name'] as String?) ?? 'Student',
        otherAvatar: m['other_avatar'] as String?,
        otherVerified: (m['other_verified'] as bool?) ?? false,
        lastMessageAt: m['last_message_at'] == null ? null : DateTime.parse(m['last_message_at'] as String).toLocal(),
        lastPreview: m['last_message_preview'] as String?,
        lastSenderId: m['last_sender_id'] as String?,
        unread: (m['unread_count'] as int?) ?? 0,
        iBlocked: (m['i_blocked'] as bool?) ?? false,
      );
}

/// text | image | file | voice
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    this.body,
    this.imagePath,
    required this.createdAt,
    this.deliveredAt,
    this.readAt,
    this.pending = false,
    this.failed = false,
    this.kind = 'text',
    this.filePath,
    this.fileName,
    this.fileSize,
    this.fileMime,
    this.durationMs,
    this.localBytes,
    this.paymentWarning = false,
  });

  final String id;
  final String senderId;
  final String? body;
  final String? imagePath;
  final DateTime createdAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final bool pending;
  final bool failed;
  final String kind;
  final String? filePath;
  final String? fileName;
  final int? fileSize;
  final String? fileMime;
  final int? durationMs;

  /// The bytes of a photo that is still sending, so the bubble can show it straight away. Never stored.
  final Uint8List? localBytes;
  final bool paymentWarning;

  bool get isText => kind == 'text';
  bool get isImage => kind == 'image';
  bool get isFile => kind == 'file';
  bool get isVoice => kind == 'voice';

  /// Where the attachment lives in storage (photos use imagePath, documents and voice notes use filePath).
  String? get mediaPath => isImage ? imagePath : filePath;

  /// Short text for lists and notifications.
  String get preview => switch (kind) {
        'image' => 'Photo',
        'voice' => 'Voice message',
        'file' => fileName ?? 'Document',
        _ => body ?? '',
      };

  factory ChatMessage.fromMap(Map<String, dynamic> m) => ChatMessage(
        id: m['id'] as String,
        senderId: m['sender_id'] as String,
        body: m['body'] as String?,
        imagePath: m['image_path'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        deliveredAt: m['delivered_at'] == null ? null : DateTime.parse(m['delivered_at'] as String).toLocal(),
        readAt: m['read_at'] == null ? null : DateTime.parse(m['read_at'] as String).toLocal(),
        kind: (m['kind'] as String?) ?? (m['image_path'] != null ? 'image' : 'text'),
        filePath: m['file_path'] as String?,
        fileName: m['file_name'] as String?,
        fileSize: (m['file_size'] as num?)?.toInt(),
        fileMime: m['file_mime'] as String?,
        durationMs: (m['duration_ms'] as num?)?.toInt(),
        paymentWarning: (m['payment_warning'] as bool?) ?? false,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'sender_id': senderId,
        'body': body,
        'image_path': imagePath,
        'created_at': createdAt.toUtc().toIso8601String(),
        'delivered_at': deliveredAt?.toUtc().toIso8601String(),
        'read_at': readAt?.toUtc().toIso8601String(),
        'kind': kind,
        'file_path': filePath,
        'file_name': fileName,
        'file_size': fileSize,
        'file_mime': fileMime,
        'duration_ms': durationMs,
        'payment_warning': paymentWarning,
      };

  ChatMessage copyWith({bool? pending, bool? failed}) => ChatMessage(
        id: id,
        senderId: senderId,
        body: body,
        imagePath: imagePath,
        createdAt: createdAt,
        deliveredAt: deliveredAt,
        readAt: readAt,
        pending: pending ?? this.pending,
        failed: failed ?? this.failed,
        kind: kind,
        filePath: filePath,
        fileName: fileName,
        fileSize: fileSize,
        fileMime: fileMime,
        durationMs: durationMs,
        localBytes: localBytes,
        paymentWarning: paymentWarning,
      );
}

class ChatRepository {
  ChatRepository(this._client, {OfflineCache? cache}) : _cache = cache;
  final SupabaseClient _client;
  final OfflineCache? _cache;

  static const pageSize = 30;
  String get myId => _client.auth.currentUser!.id;
  final Map<String, String> _signed = {};
  final Map<String, DateTime> _signedUntil = {};

  Future<List<Conversation>> conversations({DateTime? after}) async {
    final rows = await _client.rpc('my_conversations', params: {
      'p_after': after?.toUtc().toIso8601String(),
      'p_limit': pageSize,
    }) as List;
    return rows.map((r) => Conversation.fromRpc(r as Map<String, dynamic>)).toList();
  }

  /// Opens (or re-opens) a chat with a seller from their profile, with no listing attached.
  Future<String> startDirectConversation(String userId) async {
    final id = await _client.rpc('start_direct_conversation', params: {'p_user': userId});
    return id as String;
  }

  Future<String> startConversation(String listingId) async {
    final id = await _client.rpc('start_conversation', params: {'p_listing': listingId});
    return id as String;
  }

  /// Header info for a thread: the conversation snapshot plus the other person.
  Future<Conversation?> header(String conversationId) async {
    final c = await _client.from('conversations').select().eq('id', conversationId).maybeSingle();
    if (c == null) return null;
    final otherId = c['buyer_id'] == myId ? c['seller_id'] as String : c['buyer_id'] as String;
    final other = await _client
        .from('public_profiles')
        .select('id, full_name, username, seller_display_name, avatar_path, verification_status')
        .eq('id', otherId)
        .maybeSingle();
    final blocked = await _client.from('user_blocks').select('blocked_id').eq('blocker_id', myId).eq('blocked_id', otherId).maybeSingle();
    final isSellerOther = otherId == c['seller_id'];
    return Conversation(
      id: conversationId,
      listingId: c['listing_id'] as String?,
      listingTitle: c['listing_title'] as String?,
      listingImage: c['listing_image'] as String?,
      listingPrice: c['listing_price'] as num?,
      otherId: otherId,
      otherName: (isSellerOther ? (other?['seller_display_name'] as String?) : null) ??
          other?['full_name'] as String? ??
          other?['username'] as String? ??
          'Student',
      otherAvatar: other?['avatar_path'] as String?,
      otherVerified: other?['verification_status'] == 'verified',
      iBlocked: blocked != null,
    );
  }

  /// Deletes one of my own messages (text, photo, voice note or document) for everyone.
  Future<void> deleteMessage(String messageId) async {
    final res = await _client.rpc('delete_message', params: {'p_id': messageId});
    // The database cannot delete files itself; remove them through the Storage API. A failure here must not
    // undo the delete: the message is already gone.
    final paths = res is List ? res.whereType<String>().toList() : const <String>[];
    if (paths.isNotEmpty) {
      try {
        await _client.storage.from('chat').remove(paths);
      } catch (_) {/* the file is orphaned at worst */}
    }
  }

  /// "Delete chat": removes the whole conversation from my list and history. The other person keeps theirs.
  Future<void> deleteChat(String conversationId) async {
    final at = await _client.rpc('clear_chat', params: {'p_conv': conversationId});
    _cleared[conversationId] = at is String ? DateTime.parse(at).toUtc() : DateTime.now().toUtc();
    final c = _cache;
    if (c != null) {
      c.put(c.userKey('chat:$conversationId'), const []);
      c.put(c.userKey('conversations'), [for (final x in (c.list(c.userKey('conversations')) ?? const []).where((r) => r['id'] != conversationId)) x]);
    }
  }

  final Map<String, DateTime?> _cleared = {};

  /// When I last deleted this chat, or null. Messages from before that are never shown to me again.
  Future<DateTime?> _clearedAt(String conversationId) async {
    if (_cleared.containsKey(conversationId)) return _cleared[conversationId];
    try {
      final r = await _client.from('conversation_clears').select('cleared_at').eq('conversation_id', conversationId).eq('user_id', myId).maybeSingle();
      final at = r == null ? null : DateTime.parse(r['cleared_at'] as String).toUtc();
      _cleared[conversationId] = at;
      return at;
    } catch (_) {
      return null;
    }
  }

  Future<List<ChatMessage>> messages(String conversationId, {ChatMessage? before}) async {
    var q = _client.from('messages').select().eq('conversation_id', conversationId);
    final clearedAt = await _clearedAt(conversationId);
    if (clearedAt != null) q = q.gt('created_at', clearedAt.toIso8601String());
    if (before != null) {
      final ts = before.createdAt.toUtc().toIso8601String();
      q = q.or('created_at.lt.$ts,and(created_at.eq.$ts,id.lt.${before.id})');
    }
    final rows = await q.order('created_at', ascending: false).order('id', ascending: false).limit(pageSize);
    return rows.map<ChatMessage>((r) => ChatMessage.fromMap(r)).toList();
  }

  Future<ChatMessage> send(String conversationId, {String? body, String? imagePath, String? id}) async {
    final row = await _client
        .from('messages')
        .insert({
          if (id != null) 'id': id,
          'conversation_id': conversationId,
          'sender_id': myId,
          'body': body,
          'kind': imagePath != null ? 'image' : 'text',
          'image_path': imagePath,
        })
        .select()
        .single();
    return ChatMessage.fromMap(row);
  }

  /// Uploads a photo, document or voice note and sends it. Safe to repeat with the same [id].
  Future<void> sendMedia(
    String conversationId, {
    required String id,
    required String kind,
    required Uint8List bytes,
    required String ext,
    required String contentType,
    String? fileName,
    int? durationMs,
  }) =>
      sendChatMedia(
        _client,
        id: id,
        conversationId: conversationId,
        kind: kind,
        bytes: bytes,
        ext: ext,
        contentType: contentType,
        fileName: fileName,
        durationMs: durationMs,
      );

  /// Messages saved on this phone for a conversation (newest first), so a thread opens offline.
  List<ChatMessage>? cachedMessages(String conversationId) {
    final c = _cache;
    if (c == null) return null;
    final saved = c.list(c.userKey('chat:$conversationId'));
    if (saved == null) return null;
    try {
      return saved.map(ChatMessage.fromMap).toList();
    } catch (_) {
      return null;
    }
  }

  void cacheMessages(String conversationId, List<ChatMessage> messages) {
    final c = _cache;
    if (c == null) return;
    final keep = messages.where((m) => !m.pending && !m.failed).take(pageSize).toList();
    c.put(c.userKey('chat:$conversationId'), [for (final m in keep) m.toMap()]);
  }

  Conversation? cachedHeader(String conversationId) {
    final c = _cache;
    final saved = c?.list(c.userKey('chat_header:$conversationId'));
    if (saved == null || saved.isEmpty) return null;
    try {
      return Conversation.fromRpc(saved.first);
    } catch (_) {
      return null;
    }
  }

  void cacheHeader(Conversation h) {
    final c = _cache;
    c?.put(c.userKey('chat_header:${h.id}'), [h.toMap()]);
  }

  /// Marks everything waiting for me as delivered (my app is open, so it has reached me).
  Future<void> markAllDelivered() => _client.rpc('mark_all_delivered');

  /// The signed address for [path] if one is already known and still valid, else null. Lets a photo bubble
  /// show at once on a rebuild instead of waiting a frame for a future that is already finished.
  String? signedUrlIfFresh(String path) {
    final cached = _signed[path];
    if (cached != null && DateTime.now().isBefore(_signedUntil[path] ?? DateTime(0))) return cached;
    return null;
  }

  Future<String?> signedUrl(String path) async {
    // A signed address stops working after an hour. It used to be kept for the whole session, so after an
    // hour every chat photo that was not already on disk failed to load and showed an empty box.
    final cached = _signed[path];
    if (cached != null && DateTime.now().isBefore(_signedUntil[path] ?? DateTime(0))) return cached;
    try {
      final url = await _client.storage.from('chat').createSignedUrl(path, 3600);
      _signed[path] = url;
      _signedUntil[path] = DateTime.now().add(const Duration(minutes: 50));
      return url;
    } catch (_) {
      return null;
    }
  }

  Future<void> markRead(String conversationId) =>
      _client.rpc('mark_messages', params: {'p_conv': conversationId, 'p_kind': 'read'});

  /// True when either person has blocked the other. Messages cannot be sent then, in either direction.
  Future<bool> chatBlocked(String conversationId) async {
    final r = await _client.rpc('chat_is_blocked', params: {'p_conv': conversationId});
    return r == true;
  }

  Future<void> block(String userId) => _client.from('user_blocks').upsert({'blocker_id': myId, 'blocked_id': userId});

  Future<void> unblock(String userId) => _client.from('user_blocks').delete().eq('blocker_id', myId).eq('blocked_id', userId);

  RealtimeChannel channel(
    String conversationId, {
    required void Function(Map<String, dynamic> row, PostgresChangeEvent event) onMessage,
    required void Function() onTyping,
    void Function(bool on)? onRecording,
    void Function(RealtimeSubscribeStatus status)? onStatus,
  }) {
    final ch = _client.channel('chat:$conversationId', opts: const RealtimeChannelConfig(self: false));
    ch
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: conversationId),
          callback: (payload) => onMessage(
            payload.eventType == PostgresChangeEvent.delete ? payload.oldRecord : payload.newRecord,
            payload.eventType,
          ),
        )
        .onBroadcast(event: 'typing', callback: (_) => onTyping())
        .onBroadcast(event: 'recording', callback: (p) => onRecording?.call(p['on'] != false))
        .subscribe((status, _) => onStatus?.call(status));
    return ch;
  }

  void sendTyping(RealtimeChannel ch) {
    ch.sendBroadcastMessage(event: 'typing', payload: {'user': myId});
  }

  void sendRecording(RealtimeChannel ch, bool on) {
    ch.sendBroadcastMessage(event: 'recording', payload: {'user': myId, 'on': on});
  }

  void leave(RealtimeChannel ch) => _client.removeChannel(ch);
}
