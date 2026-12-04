import 'package:characters/characters.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';

/// Emoji picker that replaces the keyboard, in the same place and with the same behaviour as WhatsApp:
/// category tabs, a recent row, tap to insert at the cursor and a backspace key.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({super.key, required this.controller, this.onChanged});

  final TextEditingController controller;

  /// Called after an emoji is inserted or deleted (so the send button and typing signal can update).
  final ValueChanged<String>? onChanged;

  static const height = 280.0;

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _Category {
  const _Category(this.label, this.tab, this.emojis);
  final String label;
  final String tab;
  final List<String> emojis;
}

const _prefKey = 'recent_emojis';

const _categories = <_Category>[
  _Category('Smileys', '😀', [
    '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '🙂', '😉', '😊', '😇', '🥰', '😍', '🤩', '😘', '😋', '😛', '😜', '🤪',
    '🤗', '🤔', '🤨', '😐', '😑', '😶', '🙄', '😏', '😌', '😔', '😪', '😴', '😷', '🤒', '🤕', '🥵', '🥶', '😵', '🤯', '🥳',
    '😎', '🤓', '😕', '😟', '🙁', '😮', '😲', '😳', '🥺', '😢', '😭', '😱', '😖', '😞', '😓', '😩', '😫', '😤', '😡', '🤬',
  ]),
  _Category('Gestures', '👍', [
    '👍', '👎', '👌', '🤌', '🤏', '✌️', '🤞', '🤟', '🤘', '🤙', '👈', '👉', '👆', '👇', '☝️', '✋', '🤚', '🖐️', '🖖', '👋',
    '🤝', '🙏', '👏', '🙌', '👐', '🤲', '💪', '🫶', '✍️', '🙋', '🙆', '🙅', '🤷', '🤦', '🫡', '🫰',
  ]),
  _Category('Hearts', '❤️', [
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔', '❣️', '💕', '💞', '💓', '💗', '💖', '💘', '💝', '💯', '✨',
    '🔥', '⭐', '🌟', '🎉', '🎊', '🎁', '🏆', '🥇',
  ]),
  _Category('Campus', '📚', [
    '📚', '📖', '📝', '✏️', '🖊️', '📓', '🎓', '🏫', '🧮', '💻', '🖥️', '⌨️', '🖱️', '📱', '📞', '🔋', '🔌', '🎧', '🎤', '📷',
    '👕', '👖', '👟', '🎒', '👜', '🕶️', '⌚', '💡', '🔑', '🛏️', '🪑', '🚲', '🛵', '🚌', '📦', '🛍️', '🏷️', '💰', '💵', '💳',
  ]),
  _Category('Food', '🍔', [
    '🍞', '🥐', '🥖', '🍳', '🥞', '🧇', '🍗', '🍖', '🍔', '🍟', '🍕', '🌭', '🥪', '🌮', '🌯', '🥗', '🍝', '🍜', '🍲', '🍛',
    '🍚', '🍙', '🍎', '🍌', '🍉', '🍇', '🍓', '🍍', '🥭', '🍊', '🥕', '🌽', '🥔', '🍅', '☕', '🍵', '🥤', '🧃', '💧', '🍫',
  ]),
  _Category('Activities', '⚽', [
    '⚽', '🏀', '🏈', '⚾', '🎾', '🏐', '🏉', '🎱', '🏓', '🏸', '🥊', '🏋️', '🧘', '🏃', '🚴', '🏊', '🎮', '🎲', '🎯', '🎨',
    '🎸', '🥁', '🎹', '🎬', '🎭', '🎵', '🎶', '✈️', '🚗', '🏠', '🌍', '🌅', '🌈', '☀️', '🌧️', '⚡',
  ]),
];

class _EmojiPanelState extends State<EmojiPanel> {
  final _prefs = locator<SharedPreferences>();
  List<String> _recent = [];
  int _tab = 0; // 0 is recent when there are any

  @override
  void initState() {
    super.initState();
    _recent = _prefs.getStringList(_prefKey) ?? [];
    if (_recent.isEmpty) _tab = 1;
  }

  List<_Category> get _tabs => [
        _Category('Recent', '🕘', _recent),
        ..._categories,
      ];

  void _insert(String emoji) {
    Haptic.tap();
    final c = widget.controller;
    final sel = c.selection;
    final text = c.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, emoji);
    c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + emoji.length));
    widget.onChanged?.call(next);
    _recent = [emoji, ..._recent.where((e) => e != emoji)].take(24).toList();
    _prefs.setStringList(_prefKey, _recent);
  }

  void _backspace() {
    final c = widget.controller;
    final text = c.text;
    final sel = c.selection;
    if (text.isEmpty) return;
    Haptic.tap();
    final pos = sel.isValid ? sel.start : text.length;
    if (sel.isValid && !sel.isCollapsed) {
      final next = text.replaceRange(sel.start, sel.end, '');
      c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: sel.start));
      widget.onChanged?.call(next);
      return;
    }
    if (pos == 0) return;
    final before = text.substring(0, pos).characters.skipLast(1).toString();
    final next = before + text.substring(pos);
    c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: before.length));
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tabs = _tabs;
    final selected = tabs[_tab.clamp(0, tabs.length - 1)];
    return Container(
      height: EmojiPanel.height,
      decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
      child: Column(children: [
        SizedBox(
          height: 48,
          child: Row(children: [
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: tabs.length,
                itemBuilder: (_, i) {
                  final on = i == _tab;
                  return Semantics(
                    button: true,
                    selected: on,
                    label: tabs[i].label,
                    child: InkWell(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        width: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? p.accent : Colors.transparent, width: 2.5))),
                        child: ExcludeSemantics(child: Text(tabs[i].tab, style: TextStyle(fontSize: 24, color: on ? null : p.muted.withOpacity(0.9)))),
                      ),
                    ),
                  );
                },
              ),
            ),
            IconButton(tooltip: 'Delete', onPressed: _backspace, icon: AppIcon(AppIcons.x, color: p.ink)),
          ]),
        ),
        Expanded(
          child: selected.emojis.isEmpty
              ? Center(child: Text('Emojis you use will show up here.', style: context.text.bodySmall))
              : GridView.builder(
                  padding: const EdgeInsets.all(Space.sm),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 48),
                  itemCount: selected.emojis.length,
                  itemBuilder: (_, i) => InkResponse(
                    onTap: () => _insert(selected.emojis[i]),
                    radius: 24,
                    child: Center(child: Text(selected.emojis[i], style: const TextStyle(fontSize: 24))),
                  ),
                ),
        ),
      ]),
    );
  }
}
