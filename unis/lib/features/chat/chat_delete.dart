import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/sheets.dart';

/// Tells the conversation list to reload (a chat was deleted, or its last message was).
abstract final class ChatListEvents {
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);
}

/// Asks before deleting. Returns true only when the person confirms.
Future<bool> confirmDelete(BuildContext context, {required String title, required String message, String action = 'Delete'}) async {
  final p = context.palette;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(action, style: TextStyle(color: p.error)),
        ),
      ],
    ),
  );
  return ok == true;
}

/// One row in a message menu.
class MessageAction {
  const MessageAction(this.id, this.label, this.icon, {this.destructive = false});
  final String id;
  final String label;
  final String icon;
  final bool destructive;
}

/// A small bottom menu of actions for one message. Returns the chosen action id, or null.
Future<String?> showMessageActions(BuildContext context, List<MessageAction> actions) {
  final p = context.palette;
  return showAppSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final a in actions)
          ListTile(
            leading: AppIcon(a.icon, color: a.destructive ? p.error : p.ink),
            title: Text(a.label, style: ctx.text.bodyLarge?.copyWith(color: a.destructive ? p.error : p.ink)),
            onTap: () => Navigator.of(ctx).pop(a.id),
          ),
        const SizedBox(height: Space.sm),
      ]),
    ),
  );
}
