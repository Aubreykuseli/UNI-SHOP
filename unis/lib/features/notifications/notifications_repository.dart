import 'package:supabase_flutter/supabase_flutter.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    this.body,
    required this.data,
    required this.createdAt,
    required this.read,
  });

  final String id;
  final String type;
  final String title;
  final String? body;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final bool read;

  Map<String, dynamic> toMap() => {
        'id': id, 'type': type, 'title': title, 'body': body, 'data': data,
        'created_at': createdAt.toUtc().toIso8601String(), 'read_at': read ? DateTime.now().toUtc().toIso8601String() : null,
      };

  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: m['id'] as String,
        type: m['type'] as String,
        title: m['title'] as String,
        body: m['body'] as String?,
        data: Map<String, dynamic>.from((m['data'] as Map?) ?? const {}),
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        read: m['read_at'] != null,
      );
}

class NotificationPrefs {
  const NotificationPrefs({this.push = true, this.messages = true, this.billing = true, this.verification = true, this.emailBilling = true});
  final bool push;
  final bool messages;
  final bool billing;
  final bool verification;
  final bool emailBilling;

  NotificationPrefs copyWith({bool? push, bool? messages, bool? billing, bool? verification, bool? emailBilling}) => NotificationPrefs(
        push: push ?? this.push,
        messages: messages ?? this.messages,
        billing: billing ?? this.billing,
        verification: verification ?? this.verification,
        emailBilling: emailBilling ?? this.emailBilling,
      );
}

class NotificationsRepository {
  NotificationsRepository(this._client);
  final SupabaseClient _client;

  static const pageSize = 25;

  Future<List<AppNotification>> page({DateTime? before}) async {
    // Chat messages are delivered by push (FCM), not listed as in-app alerts.
    var q = _client.from('notifications').select().neq('type', 'message');
    if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
    final rows = await q.order('created_at', ascending: false).limit(pageSize);
    return rows.map<AppNotification>((r) => AppNotification.fromMap(r)).toList();
  }

  Future<int> unreadCount() async {
    final res = await _client.from('notifications').select('id').neq('type', 'message').isFilter('read_at', null).count(CountOption.exact);
    return res.count;
  }

  Future<void> markRead(String id) =>
      _client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  Future<void> markAllRead() => _client
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .isFilter('read_at', null);

  Future<void> delete(String id) => _client.from('notifications').delete().eq('id', id);

  Future<NotificationPrefs> prefs() async {
    final row = await _client
        .from('notification_preferences')
        .select()
        .eq('user_id', _client.auth.currentUser!.id)
        .maybeSingle();
    if (row == null) return const NotificationPrefs();
    return NotificationPrefs(
      push: row['push_enabled'] as bool,
      messages: row['messages'] as bool,
      billing: row['billing'] as bool,
      verification: row['verification'] as bool,
      emailBilling: (row['email_billing'] as bool?) ?? true,
    );
  }

  Future<void> savePrefs(NotificationPrefs p) => _client.from('notification_preferences').upsert({
        'user_id': _client.auth.currentUser!.id,
        'push_enabled': p.push,
        'messages': p.messages,
        'billing': p.billing,
        'verification': p.verification,
        'email_billing': p.emailBilling,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
}
