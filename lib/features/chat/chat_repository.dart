import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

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

  factory ChatMessage.fromMap(Map<String, dynamic> m) => ChatMessage(
        id: m['id'] as String,
        senderId: m['sender_id'] as String,
        body: m['body'] as String?,
        imagePath: m['image_path'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        deliveredAt: m['delivered_at'] == null ? null : DateTime.parse(m['delivered_at'] as String).toLocal(),
        readAt: m['read_at'] == null ? null : DateTime.parse(m['read_at'] as String).toLocal(),
      );

  ChatMessage copyWith({bool? pending, bool? failed}) => ChatMessage(
        id: id, senderId: senderId, body: body, imagePath: imagePath, createdAt: createdAt,
        deliveredAt: deliveredAt, readAt: readAt, pending: pending ?? this.pending, failed: failed ?? this.failed,
      );
}

class ChatRepository {
  ChatRepository(this._client);
  final SupabaseClient _client;

  static const pageSize = 30;
  String get myId => _client.auth.currentUser!.id;
  final Map<String, String> _signed = {};

  Future<List<Conversation>> conversations({DateTime? after}) async {
    final rows = await _client.rpc('my_conversations', params: {
      'p_after': after?.toUtc().toIso8601String(),
      'p_limit': pageSize,
    }) as List;
    return rows.map((r) => Conversation.fromRpc(r as Map<String, dynamic>)).toList();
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

  Future<List<ChatMessage>> messages(String conversationId, {ChatMessage? before}) async {
    var q = _client.from('messages').select().eq('conversation_id', conversationId);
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
        .insert({if (id != null) 'id': id, 'conversation_id': conversationId, 'sender_id': myId, 'body': body, 'image_path': imagePath})
        .select()
        .single();
    return ChatMessage.fromMap(row);
  }

  Future<String> uploadImage(String conversationId, Uint8List bytes) async {
    final path = '$conversationId/$myId/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage.from('chat').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', cacheControl: '3600', upsert: false),
        );
    return path;
  }

  Future<String?> signedUrl(String path) async {
    final cached = _signed[path];
    if (cached != null) return cached;
    try {
      final url = await _client.storage.from('chat').createSignedUrl(path, 3600);
      _signed[path] = url;
      return url;
    } catch (_) {
      return null;
    }
  }

  Future<void> markRead(String conversationId) =>
      _client.rpc('mark_messages', params: {'p_conv': conversationId, 'p_kind': 'read'});

  Future<void> block(String userId) => _client.from('user_blocks').upsert({'blocker_id': myId, 'blocked_id': userId});

  Future<void> unblock(String userId) => _client.from('user_blocks').delete().eq('blocker_id', myId).eq('blocked_id', userId);

  RealtimeChannel channel(
    String conversationId, {
    required void Function(Map<String, dynamic> row, PostgresChangeEvent event) onMessage,
    required void Function() onTyping,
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
        .subscribe();
    return ch;
  }

  void sendTyping(RealtimeChannel ch) {
    ch.sendBroadcastMessage(event: 'typing', payload: {'user': myId});
  }

  void leave(RealtimeChannel ch) => _client.removeChannel(ch);
}
