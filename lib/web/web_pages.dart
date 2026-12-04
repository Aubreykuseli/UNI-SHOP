import 'package:flutter/material.dart';
import '../core/ui/web_back.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/theme/tokens.dart';
import '../core/ui/app_scaffold.dart';
import '../core/ui/icons.dart';
import '../core/ui/layout.dart';
import 'web_contact_form.dart';

enum _InfoKind { about, help, safety, contact }

class _Block {
  const _Block(this.heading, this.body);
  final String heading;
  final String body;
}

/// Static information pages for the website: how it works, help, safety and contact.
class WebInfoPage extends StatelessWidget {
  const WebInfoPage.about({super.key}) : _kind = _InfoKind.about;
  const WebInfoPage.help({super.key}) : _kind = _InfoKind.help;
  const WebInfoPage.safety({super.key}) : _kind = _InfoKind.safety;
  const WebInfoPage.contact({super.key}) : _kind = _InfoKind.contact;

  final _InfoKind _kind;

  /// The address of this page on the website.
  String get path => switch (_kind) {
        _InfoKind.about => '/about',
        _InfoKind.help => '/help',
        _InfoKind.safety => '/safety',
        _InfoKind.contact => '/contact',
      };

  String get _title => switch (_kind) {
        _InfoKind.about => 'About us',
        _InfoKind.help => 'Help and FAQ',
        _InfoKind.safety => 'Safety guidelines',
        _InfoKind.contact => 'Contact us',
      };

  String get _intro => switch (_kind) {
        _InfoKind.about => 'UNI-SHOP connects students in Malawi who want to buy and sell products and services on and around their campus.',
        _InfoKind.help => 'Quick answers to the questions students ask most.',
        _InfoKind.safety => 'Simple habits that keep every deal safe. Please read them before you meet anyone.',
        _InfoKind.contact => 'Questions, problems or ideas? We read every message.',
      };

  List<_Block> get _blocks => switch (_kind) {
        _InfoKind.about => const [
            _Block('Who we are', 'UNI-SHOP is a student marketplace built in Malawi by MTech Systems, for students in Malawian colleges and universities.'),
            _Block('Our mission', 'Make it simple and safe for students to buy, sell and find services without leaving their campus community.'),
            _Block('Find what you need', 'Browse products and services posted by students, filter by category and campus, and save listings you like.'),
            _Block('Talk to the seller', 'Message the seller inside UNI-SHOP or chat on WhatsApp. Agree the price, the place and the time yourselves.'),
            _Block('Sell your own things', 'Create a seller account, post a listing with photos and a price, and answer messages from interested students.'),
            _Block('Pay each other directly', 'UNI-SHOP does not handle payments between students. You pay and get paid outside the app, in person.'),
            _Block('Verified sellers', 'Sellers can verify their identity and get a verified badge so buyers know who they are dealing with.'),
          ],
        _InfoKind.help => const [
            _Block('Is UNI-SHOP free?', 'Yes. Buying is free. Sellers can keep ${AppConfig.freeListingLimit} live listings for free and can subscribe to post more.'),
            _Block('How do I pay for an item?', 'You pay the seller directly when you meet. UNI-SHOP does not take or hold the money for a deal.'),
            _Block('How do I contact a seller?', 'Open a listing and choose Message seller, or Chat on WhatsApp. You need an account to send messages.'),
            _Block('How do I become a seller?', 'Use Post listing in the top bar, then finish the short seller setup. Verification is optional but recommended.'),
            _Block('How do I report a problem?', 'Use the flag button on a listing or a profile. Our team reviews every report.'),
            _Block('I forgot my password', 'On the sign in page choose Forgot password and follow the steps. A code is sent to your email.'),
          ],
        _InfoKind.safety => const [
            _Block('Meet in public', 'Meet on campus in a busy, well lit place such as the library, a cafeteria or a student centre.'),
            _Block('Check before you pay', 'Look at the item or confirm the service first. Pay only when you are happy with what you receive.'),
            _Block('Never pay in advance', 'Do not send money for something you have not seen, even if the seller promises to deliver later.'),
            _Block('Bring a friend', 'For larger purchases, go with someone you trust and tell a friend where you are going.'),
            _Block('Protect your details', 'Keep your passwords and codes private. UNI-SHOP staff will never ask for them.'),
            _Block('Report anything suspicious', 'Use the report button on a listing or profile. Blocking a person stops them from messaging you.'),
          ],
        _InfoKind.contact => const [],
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    return AppScaffold(
      appBar: AppBar(
        title: Text(_title, style: t.titleLarge),
        centerTitle: false,
        automaticallyImplyLeading: false,
        leading: appBarBack(context, onPressed: () => Navigator.of(context).maybePop()),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            ContentWidth(
              maxWidth: _kind == _InfoKind.contact ? 1000 : 760,
              padding: const EdgeInsets.symmetric(horizontal: Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: Space.xl),
                  // The title is in the app bar above: the page does not repeat it, it starts with the intro.
                  Text(_intro, style: t.bodyLarge?.copyWith(color: p.muted)),
                  const SizedBox(height: Space.xl),
                  for (final b in _blocks) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: Space.md),
                      padding: const EdgeInsets.all(Space.lg),
                      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.heading, style: t.titleMedium),
                          const SizedBox(height: Space.xs),
                          SelectableText(b.body, style: t.bodyLarge),
                        ],
                      ),
                    ),
                  ],
                  if (_kind == _InfoKind.contact) const _ContactSection(),
                  const SizedBox(height: Space.lg),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Contact page body: the message form next to the contact details and location.
class _ContactSection extends StatelessWidget {
  const _ContactSection();

  Widget _detail(BuildContext context, String icon, String title, Widget body) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: Radii.rMd),
            child: Center(child: AppIcon(icon, size: 20, color: p.primary)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(title, style: context.text.titleMedium), const SizedBox(height: 2), body],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final muted = t.bodyLarge?.copyWith(color: p.muted);

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Contact details', style: t.titleLarge),
        const SizedBox(height: Space.lg),
        _detail(
          context,
          AppIcons.mail,
          'Email',
          InkWell(
            onTap: () => launchUrl(Uri.parse('mailto:${AppConfig.supportEmail}?subject=${Uri.encodeComponent('UNI-SHOP')}')),
            child: Text(AppConfig.supportEmail, style: t.bodyLarge?.copyWith(color: p.link)),
          ),
        ),
        _detail(
          context,
          AppIcons.mapPin,
          'Location',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppConfig.contactLocation, style: muted),
              const SizedBox(height: Space.xs),
              InkWell(
                onTap: () => launchUrl(Uri.parse(AppConfig.contactMapUrl), mode: LaunchMode.externalApplication),
                child: Text('View on map', style: t.bodyMedium?.copyWith(color: p.link, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        _detail(context, AppIcons.clock, 'Hours', Text(AppConfig.contactHours, style: muted)),
        _detail(context, AppIcons.message, 'Response time', Text('We usually reply within two working days.', style: muted)),
        Text('Please include the email you signed up with and a short description of what happened.', style: t.bodyMedium?.copyWith(color: p.muted)),
      ],
    );

    final form = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: const WebContactForm(),
    );

    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 640) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: form),
            const SizedBox(width: Space.xl),
            Expanded(flex: 2, child: details),
          ],
        );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [form, const SizedBox(height: Space.xl), details]);
    });
  }
}
