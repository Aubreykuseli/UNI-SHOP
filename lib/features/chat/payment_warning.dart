import 'package:flutter/material.dart';

import '../../core/ui/feedback.dart';

final RegExp _pressure = RegExp(
  r'advance|deposit|up-?front|pay (me )?first|send (me )?(the )?(money|cash|payment)|airtel ?money|mpamba|western union|before (you )?(see|meet|collect)',
  caseSensitive: false,
);

/// True when a message talks about paying in advance, which is how most marketplace scams start.
bool mentionsAdvancePayment(String? text) => text != null && _pressure.hasMatch(text);

class PaymentWarningBanner extends StatelessWidget {
  const PaymentWarningBanner({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: InlineNotice(
          'Be careful: never pay in advance or send money before you meet and check the item. UNI-SHOP cannot recover payments made outside the app. You can report this chat from the menu.',
          isError: false,
        ),
      );
}
