import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/app_scaffold.dart';

const String _updated = 'Last updated 26 November 2026';

/// A titled block of paragraphs in a legal document.
class LegalSection {
  const LegalSection(this.heading, this.paragraphs);
  final String heading;
  final List<String> paragraphs;
}

/// Terms of Service and Privacy Policy, opened from Settings and the account menu.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Legal', style: context.text.titleLarge),
        centerTitle: false,
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: ListView(children: [
          ContentWidth(
            maxWidth: 560,
            child: Column(children: [
              const SizedBox(height: Space.md),
              _LegalTile(
                icon: AppIcons.fileText,
                label: 'Terms of Service',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalDocScreen(title: 'Terms of Service', sections: termsSections))),
              ),
              const Divider(),
              _LegalTile(
                icon: AppIcons.lock,
                label: 'Privacy Policy',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalDocScreen(title: 'Privacy Policy', sections: privacySections))),
              ),
              const Divider(),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _LegalTile extends StatelessWidget {
  const _LegalTile({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        minVerticalPadding: Space.md,
        leading: AppIcon(icon, color: context.palette.ink),
        title: Text(label, style: context.text.titleMedium),
        trailing: AppIcon(AppIcons.chevronRight, color: context.palette.muted),
        onTap: () {
          Haptic.tap();
          onTap();
        },
      );
}

class LegalDocScreen extends StatelessWidget {
  const LegalDocScreen({super.key, required this.title, required this.sections});

  final String title;
  final List<LegalSection> sections;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(
        title: Text(title, style: context.text.titleLarge),
        centerTitle: false,
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ContentWidth(
            maxWidth: 640,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: Space.lg),
              Text(_updated, style: context.text.bodySmall?.copyWith(color: p.muted)),
              for (var i = 0; i < sections.length; i++) ...[
                const SizedBox(height: Space.xl),
                Semantics(header: true, child: Text('${i + 1}. ${sections[i].heading}', style: context.text.titleLarge)),
                for (final para in sections[i].paragraphs) ...[
                  const SizedBox(height: Space.sm),
                  Text(para, style: context.text.bodyLarge),
                ],
              ],
              const SizedBox(height: Space.xxl),
            ]),
          ),
        ),
      ),
    );
  }
}

const List<LegalSection> termsSections = [
  LegalSection('About UNI-SHOP', [
    'UNI-SHOP is a marketplace where students at Malawian colleges and universities post, find, buy and sell products and services. We provide the platform. We are not the buyer or the seller in any deal, and we do not handle payments, delivery or returns between users.',
    'By creating an account or using the app you agree to these terms. If you do not agree, please do not use UNI-SHOP.',
  ]),
  LegalSection('Your account', [
    'Give accurate information when you register and keep it up to date. Keep your password private. You are responsible for what happens under your account. Tell us straight away if you think someone else has used it.',
    'You must be old enough to enter an agreement where you live, or have the permission of a parent or guardian.',
  ]),
  LegalSection('Buyers and sellers', [
    'You choose to be a buyer or a seller when you sign up. Buyers can switch to a seller account later by completing the seller setup. Sellers can also buy.',
    'Browsing is open to guests. Posting, messaging, saving and other actions need an account.',
  ]),
  LegalSection('Seller plans and payments', [
    'Everyone can have 4 live listings for free, products and services together. Marking a listing sold, archiving it or deleting it frees a slot. Free listings can have up to 2 photos each. To have more than 4 live listings, or more than 2 photos on a listing, you need an active weekly or monthly plan. When a plan ends, your 4 oldest live listings stay on and the others are archived, not deleted, until you renew.',
    'Plan payments are made inside the app through our payment provider, PayChangu, using mobile money or card. We do not store your full card or mobile money details. Deals between buyers and sellers are paid for outside the app, directly between them.',
  ]),
  LegalSection('Listings and content', [
    'You are responsible for everything you post: listings, photos, descriptions, prices, messages, reviews and profile details. Post only what you own or have the right to sell. Describe it honestly, use real photos, and keep prices and availability current.',
    'Do not post anything illegal, stolen, counterfeit, unsafe or misleading. This includes weapons, drugs, adult content, items that promote hate or violence, and exam papers or services that help people cheat. We filter text for offensive language and may remove content, or restrict accounts, that break these rules.',
  ]),
  LegalSection('Meeting and paying safely', [
    'Meet in public places on campus where you can, check the item or service before you pay, and be careful with advance payments. UNI-SHOP does not guarantee the quality, safety or legality of what users offer, or that a buyer or seller will keep their word.',
  ]),
  LegalSection('Verification and badges', [
    'ID and face verification is optional. A verified badge means a person passed our check at that time. It is not a guarantee of how someone will behave or of the quality of what they sell.',
  ]),
  LegalSection('Reviews, reports and blocking', [
    'Reviews and recommendations must be honest and based on real dealings. You can report listings and people, and block people you do not want to hear from. We review reports and act where these terms are broken.',
  ]),
  LegalSection('Suspension and ending your account', [
    'We may suspend or remove accounts or content that break these terms, put others at risk, or harm the service. You can stop using UNI-SHOP at any time. To have your account deleted, email us at ${AppConfig.supportEmail}.',
  ]),
  LegalSection('Our responsibility', [
    'We work to keep UNI-SHOP available and accurate, but the service is provided as it is. To the extent the law allows, we are not responsible for losses that come from deals between users, from content users post, or from the service being unavailable for a time.',
  ]),
  LegalSection('Changes and contact', [
    'We may update these terms as the app grows. If a change matters, we will tell you in the app. Using UNI-SHOP after a change means you accept it.',
    'Questions? Email ${AppConfig.supportEmail}.',
  ]),
];

const List<LegalSection> privacySections = [
  LegalSection('What we collect', [
    'Account details: your name, username, email address, phone number, university and campus, and your password in protected form.',
    'Profile and seller details: your photo and bio, and for sellers a display name, WhatsApp number and meeting area.',
    'Listings and messages: what you post, including photos, prices and any location you set, and the messages you send in the app.',
    'Verification: if you choose to verify, a photo of your ID and a selfie.',
    'Activity: views, saves, contact taps and shares on listings, so sellers can see how their listings perform.',
    'Device and diagnostics: a push alert token, the app version and crash reports.',
    'Payments: for seller plans, the payment reference, mobile money operator and the last four digits of the number used. We do not keep full numbers.',
  ]),
  LegalSection('How we use it', [
    'To run your account, show listings, let buyers and sellers talk, send alerts you have asked for, review verification requests, take plan payments, keep the community safe and fix problems.',
    'Your device location is only used when you ask for it, for example to sort listings by distance or to show a route. It is used to work out the result and is not kept as a history.',
  ]),
  LegalSection('What others can see', [
    'Your public profile shows your name or seller name, photo, bio, verification badge, ratings and active listings. Your university and campus are shown only if you leave that option on in your privacy settings. Your email address and phone number are not shown on your profile.',
    'A seller\'s WhatsApp number is shared when a buyer taps to contact them.',
  ]),
  LegalSection('Who we share data with', [
    'We do not sell your data. We use trusted providers to run the service: Supabase for hosting, database and sign in; Firebase for push alerts; Sentry for crash reports; PayChangu for plan payments; and Geoapify for maps and routes. They only get what they need to do their job.',
    'We may share information when the law requires it or when needed to protect people from harm.',
  ]),
  LegalSection('Payments between students', [
    'UNI-SHOP does not handle payments between students. Meet, check the item, then pay directly. You can share payment details in the chat and send a screenshot as proof.',
  ]),
  LegalSection('Verification photos', [
    'ID and selfie photos are kept in private storage and used only to review your verification request.',
  ]),
  LegalSection('How long we keep data', [
    'We keep your data while your account is open. When you ask us to delete your account, we remove your personal data, except what we must keep for security, fraud prevention or the law.',
  ]),
  LegalSection('Your choices', [
    'You can edit your profile, choose whether your university is shown and whether people can recommend you, switch alert types on or off, block people, and delete your listings at any time from the app.',
  ]),
  LegalSection('Security', [
    'We protect data with encrypted connections and access rules in our database. No system is perfectly secure, so please use a strong password and keep it private.',
  ]),
  LegalSection('Children', [
    'UNI-SHOP is for students. It is not meant for young children, and we do not knowingly collect their data.',
  ]),
  LegalSection('Changes and contact', [
    'We will update this policy if we change how we handle data, and tell you in the app if the change matters.',
    'To ask about your data or request deletion, email ${AppConfig.supportEmail}.',
  ]),
];
