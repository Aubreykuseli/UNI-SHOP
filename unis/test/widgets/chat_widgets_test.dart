import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/theme/tokens.dart';
import 'package:uni_shop/core/ui/icons.dart';
import 'package:uni_shop/core/ui/network_banner.dart';
import 'package:uni_shop/core/ui/state_message.dart';
import 'package:uni_shop/features/chat/chat_bubbles.dart';
import 'package:uni_shop/features/chat/chat_repository.dart';
import 'package:uni_shop/features/chat/emoji_panel.dart';

import '../helpers.dart';

ChatMessage msg({bool pending = false, bool failed = false, DateTime? delivered, DateTime? read, String? body = 'Hello there'}) => ChatMessage(
      id: 'm1',
      senderId: 'me',
      body: body,
      createdAt: DateTime(2026, 11, 28, 9, 5),
      deliveredAt: delivered,
      readAt: read,
      pending: pending,
      failed: failed,
    );

AppIcon tickIcon(WidgetTester t) => t.widget<AppIcon>(find.descendant(of: find.byType(MessageTicks), matching: find.byType(AppIcon)));

void main() {
  setUp(() async {
    await setUpTestLocator();
  });

  group('ticks', () {
    testWidgets('clock while sending', (t) async {
      await t.pumpWidget(testApp(Scaffold(body: MessageTicks(message: msg(pending: true)))));
      expect(tickIcon(t).icon, AppIcons.clock);
    });

    testWidgets('one grey tick when sent and the other person is offline', (t) async {
      await t.pumpWidget(testApp(Scaffold(body: MessageTicks(message: msg()))));
      expect(tickIcon(t).icon, AppIcons.check);
      expect(tickIcon(t).color, isNot(Brand.readTick));
    });

    testWidgets('two grey ticks when delivered but not opened', (t) async {
      await t.pumpWidget(testApp(Scaffold(body: MessageTicks(message: msg(delivered: DateTime(2026, 11, 28, 9, 6))))));
      expect(tickIcon(t).icon, AppIcons.checkCheck);
      expect(tickIcon(t).color, isNot(Brand.readTick));
    });

    testWidgets('two blue ticks when read', (t) async {
      await t.pumpWidget(testApp(Scaffold(body: MessageTicks(message: msg(delivered: DateTime(2026, 11, 28, 9, 6), read: DateTime(2026, 11, 28, 9, 7))))));
      expect(tickIcon(t).icon, AppIcons.checkCheck);
      expect(tickIcon(t).color, Brand.readTick);
    });

    testWidgets('alert when it could not be sent', (t) async {
      await t.pumpWidget(testApp(Scaffold(body: MessageTicks(message: msg(failed: true)))));
      expect(tickIcon(t).icon, AppIcons.alert);
    });
  });

  testWidgets('my text bubble shows the text, the time and a tick', (t) async {
    final repo = ChatRepository(await setUpTestLocator());
    await t.pumpWidget(testApp(Scaffold(body: MessageBubble(message: msg(), mine: true, tightBelow: false, repo: repo))));
    expect(find.text('Hello there'), findsOneWidget);
    expect(find.text('09:05'), findsOneWidget);
    expect(find.byType(MessageTicks), findsOneWidget);
  });

  testWidgets('their bubble has no ticks', (t) async {
    final repo = ChatRepository(await setUpTestLocator());
    await t.pumpWidget(testApp(Scaffold(body: MessageBubble(message: msg(), mine: false, tightBelow: false, repo: repo))));
    expect(find.byType(MessageTicks), findsNothing);
  });

  testWidgets('a failed message says how to retry', (t) async {
    final repo = ChatRepository(await setUpTestLocator());
    var retried = false;
    await t.pumpWidget(testApp(Scaffold(body: MessageBubble(message: msg(failed: true), mine: true, tightBelow: false, repo: repo, onRetry: () => retried = true))));
    expect(find.text('Not sent. Tap to try again'), findsOneWidget);
    await t.tap(find.text('Hello there'));
    expect(retried, isTrue);
  });

  testWidgets('a document bubble shows name, type and size', (t) async {
    final repo = ChatRepository(await setUpTestLocator());
    final m = ChatMessage(id: 'd', senderId: 'me', createdAt: DateTime(2026, 11, 28, 9, 5), kind: 'file', filePath: 'c/u/r.pdf', fileName: 'Receipt.pdf', fileSize: 52000);
    await t.pumpWidget(testApp(Scaffold(body: MessageBubble(message: m, mine: true, tightBelow: false, repo: repo))));
    expect(find.text('Receipt.pdf'), findsOneWidget);
    expect(find.textContaining('PDF'), findsOneWidget);
    expect(find.textContaining('51 KB'), findsOneWidget);
  });

  testWidgets('emoji panel inserts at the cursor and deletes', (t) async {
    final c = TextEditingController(text: 'ab');
    c.selection = const TextSelection.collapsed(offset: 1);
    await t.pumpWidget(testApp(Scaffold(body: Align(alignment: Alignment.bottomCenter, child: EmojiPanel(controller: c)))));
    await t.tap(find.text('😂').last);
    await t.pump();
    expect(c.text, 'a😂b');
    await t.tap(find.byTooltip('Delete'));
    await t.pump();
    expect(c.text, 'ab');
  });

  testWidgets('load failures read the same everywhere', (t) async {
    var tried = 0;
    await t.pumpWidget(testApp(Scaffold(body: StateMessage.loadFailed(what: 'messages', onRetry: () => tried++))));
    expect(find.text('Could not load messages'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    await t.tap(find.text('Try again'));
    expect(tried, 1);
  });

  testWidgets('offline strip takes no space when nothing is registered', (t) async {
    await t.pumpWidget(testApp(const Scaffold(body: Column(children: [NetworkBanner(), Text('content')]))));
    expect(find.text('content'), findsOneWidget);
    expect(find.textContaining('offline'), findsNothing);
  });
}
