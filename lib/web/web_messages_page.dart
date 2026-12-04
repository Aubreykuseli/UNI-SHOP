import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';
import '../core/ui/icons.dart';
import '../core/ui/state_message.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/conversations_screen.dart';
import 'web_layout.dart';

/// Messages on the website: the conversation list on the left and the open chat on the right.
/// Narrow content areas fall back to the plain list that opens a chat as a page.
class WebMessagesPage extends StatefulWidget {
  const WebMessagesPage({super.key});

  @override
  State<WebMessagesPage> createState() => _WebMessagesPageState();
}

class _WebMessagesPageState extends State<WebMessagesPage> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 760) return const ConversationsScreen();
      return Row(
        children: [
          SizedBox(
            width: 360,
            child: ConversationsScreen(
              selectedId: _selected,
              onOpen: (id) => setState(() => _selected = id),
              onDeleted: (id) => setState(() => _selected = null),
            ),
          ),
          VerticalDivider(width: 1, color: p.border),
          Expanded(
            child: _selected == null
                ? const StateMessage(
                    icon: AppIcons.message,
                    title: 'Select a conversation',
                    message: 'Pick a chat on the left to read and reply.',
                  )
                : ChatScreen(key: ValueKey(_selected), conversationId: _selected!, onClosed: () => setState(() => _selected = null)),
          ),
        ],
      );
    });
  }
}
