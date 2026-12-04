import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/services/presence_service.dart';
import 'package:uni_shop/core/utils/formatters.dart';
import 'package:uni_shop/features/chat/chat_bubbles.dart';
import 'package:uni_shop/features/chat/chat_repository.dart';

Map<String, dynamic> row(Map<String, dynamic> extra) => {
      'id': 'm1',
      'sender_id': 'u1',
      'created_at': '2026-11-27T10:00:00+00:00',
      ...extra,
    };

void main() {
  group('messages', () {
    test('text, photo, document and voice rows are told apart', () {
      expect(ChatMessage.fromMap(row({'body': 'hi'})).isText, isTrue);
      expect(ChatMessage.fromMap(row({'kind': 'image', 'image_path': 'c/u/a.jpg'})).isImage, isTrue);
      final doc = ChatMessage.fromMap(row({'kind': 'file', 'file_path': 'c/u/a.pdf', 'file_name': 'Receipt.pdf', 'file_size': 52000}));
      expect(doc.isFile, isTrue);
      expect(doc.preview, 'Receipt.pdf');
      final voice = ChatMessage.fromMap(row({'kind': 'voice', 'file_path': 'c/u/v.m4a', 'duration_ms': 7400}));
      expect(voice.isVoice, isTrue);
      expect(voice.preview, 'Voice message');
      expect(voice.durationMs, 7400);
    });

    test('older photo rows without a kind still show as photos', () {
      final m = ChatMessage.fromMap(row({'image_path': 'c/u/a.jpg'}));
      expect(m.isImage, isTrue);
      expect(m.preview, 'Photo');
    });

    test('saving a message for offline use keeps everything', () {
      final m = ChatMessage.fromMap(row({'kind': 'voice', 'file_path': 'c/u/v.m4a', 'duration_ms': 3000, 'read_at': '2026-11-27T10:01:00+00:00'}));
      final back = ChatMessage.fromMap(m.toMap());
      expect(back.kind, 'voice');
      expect(back.durationMs, 3000);
      expect(back.readAt, isNotNull);
    });

    test('status words follow the ticks', () {
      final sent = ChatMessage.fromMap(row({'body': 'a'}));
      expect(messageStatusLabel(sent), 'Sent');
      expect(messageStatusLabel(sent.copyWith(pending: true)), 'Sending');
      expect(messageStatusLabel(sent.copyWith(failed: true)), 'Not sent. Tap to try again');
      expect(messageStatusLabel(ChatMessage.fromMap(row({'body': 'a', 'delivered_at': '2026-11-27T10:00:05+00:00'}))), 'Delivered');
      expect(messageStatusLabel(ChatMessage.fromMap(row({'body': 'a', 'delivered_at': '2026-11-27T10:00:05+00:00', 'read_at': '2026-11-27T10:00:09+00:00'}))), 'Read');
    });
  });

  group('labels', () {
    final now = DateTime(2026, 11, 28, 15, 30);

    test('day chips', () {
      expect(dayLabel(DateTime(2026, 11, 28, 1), now), 'Today');
      expect(dayLabel(DateTime(2026, 11, 27, 23), now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 11, 25), now), 'Wednesday');
      expect(dayLabel(DateTime(2026, 11, 1), now), '1 Nov');
      expect(dayLabel(DateTime(2025, 11, 1), now), '1 Nov 2025');
    });

    test('last seen', () {
      expect(lastSeenLabel(DateTime(2026, 11, 28, 9, 5), now), 'last seen today at 09:05');
      expect(lastSeenLabel(DateTime(2026, 11, 27, 22, 40), now), 'last seen yesterday at 22:40');
      expect(lastSeenLabel(DateTime(2026, 11, 12, 8, 0), now), 'last seen 12 Nov at 08:00');
      expect(lastSeenLabel(DateTime(2025, 11, 12, 8, 0), now), 'last seen 12 Nov 2025 at 08:00');
    });

    test('presence line', () {
      expect(const PeerPresence().label(), '');
      expect(const PeerPresence(known: true, online: true).label(), 'online');
      expect(PeerPresence(known: true, lastSeen: DateTime(2026, 11, 28, 9, 5)).label(now), 'last seen today at 09:05');
    });

    test('file sizes and types', () {
      expect(fileSizeLabel(900), '900 B');
      expect(fileSizeLabel(52000), '51 KB');
      expect(fileSizeLabel(3 * 1024 * 1024), '3.0 MB');
      expect(voiceTime(const Duration(seconds: 75)), '1:15');
    });
  });
}
