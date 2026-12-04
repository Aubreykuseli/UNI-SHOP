import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../settings/legal_screen.dart';

/// One calm line of consent with the two documents as links, shown wherever an account is made or a social
/// sign in starts. [lead] is the verb phrase: "By continuing" or "By creating an account".
class ConsentText extends StatefulWidget {
  const ConsentText({super.key, this.lead = 'By continuing'});

  final String lead;

  @override
  State<ConsentText> createState() => _ConsentTextState();
}

class _ConsentTextState extends State<ConsentText> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()..onTap = () => _open('Terms of Service', termsSections);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()..onTap = () => _open('Privacy Policy', privacySections);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  void _open(String title, List<LegalSection> sections) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalDocScreen(title: title, sections: sections)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = context.text.bodySmall?.copyWith(color: p.muted, height: 1.45);
    final link = base?.copyWith(color: p.link, fontWeight: AppType.strong);
    return Semantics(
      container: true,
      child: Text.rich(
        TextSpan(style: base, children: [
          TextSpan(text: '${widget.lead}, you agree to our '),
          TextSpan(text: 'Terms of Service', style: link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
          const TextSpan(text: '. We never show your phone number or email on your profile.'),
        ]),
        textAlign: TextAlign.center,
      ),
    );
  }
}
