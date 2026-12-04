import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/auth_frame.dart';
import '../../../core/ui/app_scaffold.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../posting/post_flow.dart';
import '../../posting/post_wizard_screen.dart';
import '../../profile/presentation/verification_screen.dart';
import '../data/models.dart';
import 'registration/registration_controller.dart';
import 'registration/registration_screen.dart';

/// Remembers that an account was just finished, so the app can show the welcome screen once before the home
/// screen. It is armed before the account is saved (saving switches the app to the home shell) and cleared when
/// the person leaves the welcome screen.
class WelcomeController extends ChangeNotifier {
  WelcomeController._();

  static final WelcomeController instance = WelcomeController._();

  String? _name;
  AppRole? _role;
  bool _pending = false;

  bool get pending => _pending;
  String get firstName {
    final n = (_name ?? '').trim();
    return n.isEmpty ? '' : n.split(RegExp(r'\s+')).first;
  }

  AppRole? get role => _role;

  void arm({required String name, required AppRole? role}) {
    _name = name;
    _role = role;
    _pending = true;
    notifyListeners();
  }

  void clear() {
    if (!_pending) return;
    _pending = false;
    notifyListeners();
  }
}

/// Shown once after sign up: a gentle success mark, a greeting and a short "what to do next" list.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  /// Leaves the welcome screen, then (after the home screen has built) runs the chosen action.
  void _go(VoidCallback? action) {
    WelcomeController.instance.clear();
    if (action == null) return;
    Future<void>.delayed(const Duration(milliseconds: 450), () => action());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final w = WelcomeController.instance;
    final seller = w.role == AppRole.seller;
    final name = w.firstName;

    final items = <_NextItem>[
      _NextItem(
        icon: AppIcons.compass,
        title: 'Browse your campus',
        body: 'See what students near you are selling.',
        onTap: () => _go(() => AppNavigator.goToTab(AppNavigator.tabBrowse)),
      ),
      if (seller) ...[
        _NextItem(
          icon: AppIcons.plus,
          title: 'Post your first listing',
          body: 'Your first ${AppConfig.freeListingLimit} listings are free.',
          onTap: () => _go(() {
            final nav = AppNavigator.activeNav;
            nav?.push(MaterialPageRoute<void>(builder: (_) => canPostListings ? const PostWizardScreen() : const RegistrationScreen(mode: WizardMode.sellerUpgrade)));
          }),
        ),
        _NextItem(
          icon: AppIcons.shieldCheck,
          title: 'Get verified',
          body: 'A verified badge helps buyers trust you.',
          onTap: () => _go(() => AppNavigator.activeNav?.push(MaterialPageRoute<void>(builder: (_) => const VerificationScreen()))),
        ),
      ] else ...[
        _NextItem(
          icon: AppIcons.message,
          title: 'Message a seller',
          body: 'Ask questions and agree a meeting spot.',
          onTap: () => _go(() => AppNavigator.goToTab(AppNavigator.tabMessages)),
        ),
        _NextItem(
          icon: AppIcons.store,
          title: 'Start selling',
          body: 'Have something to sell? Set up in a minute.',
          onTap: () => _go(() => AppNavigator.activeNav?.push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade)))),
        ),
      ],
    ];

    return AppScaffold(
      body: AuthFrame(
        headline: 'Welcome to your campus marketplace.',
        subline: 'Your account is ready. Browse, chat and sell with students you can trust.',
        child: SafeArea(
          child: CenteredScroll(
            child: ContentWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _SuccessMark()),
                  const SizedBox(height: Space.xl),
                  Semantics(
                    header: true,
                    child: Text(name.isEmpty ? 'You are all set!' : 'Welcome, $name!', textAlign: TextAlign.center, style: t.displaySmall),
                  ),
                  const SizedBox(height: Space.sm),
                  Text('Your account is ready. Here is what to do next.', textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: p.muted)),
                  const SizedBox(height: Space.xl),
                  for (var i = 0; i < items.length; i++) ...[
                    _Staggered(index: i, child: _NextTile(item: items[i])),
                    const SizedBox(height: Space.md),
                  ],
                  const SizedBox(height: Space.md),
                  AppButton(label: 'Start exploring', onPressed: () => _go(null)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NextItem {
  const _NextItem({required this.icon, required this.title, required this.body, required this.onTap});

  final String icon;
  final String title;
  final String body;
  final VoidCallback onTap;
}

class _NextTile extends StatelessWidget {
  const _NextTile({required this.item});

  final _NextItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    return Semantics(
      button: true,
      label: '${item.title}. ${item.body}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rLg,
        onTap: () {
          Haptic.tap();
          item.onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(color: p.surface, borderRadius: Radii.rLg, border: Border.all(color: p.border)),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.primary.withAlpha(22), borderRadius: BorderRadius.circular(14)),
                child: AppIcon(item.icon, size: 22, color: p.primary),
              ),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, style: t.titleMedium?.copyWith(fontWeight: AppType.heavy)),
                    const SizedBox(height: 2),
                    Text(item.body, style: t.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              AppIcon(AppIcons.chevronRight, size: 20, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades and lifts each tile in one after the other.
class _Staggered extends StatelessWidget {
  const _Staggered({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 120),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: child)),
      child: child,
    );
  }
}

/// A green circle that pops in with a check mark and one soft ring that fades outward.
class _SuccessMark extends StatelessWidget {
  const _SuccessMark();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = context.reduceMotion;
    Widget disc(double scale) => Container(
          width: 88,
          height: 88,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.success),
          child: Transform.scale(scale: scale, child: const AppIcon(AppIcons.check, size: 44, color: Colors.white, strokeWidth: 3)),
        );
    if (still) return disc(1);
    return SizedBox(
      width: 140,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 1100),
            curve: Curves.easeOut,
            builder: (context, v, _) => Opacity(
              opacity: (1 - v) * 0.35,
              child: Container(
                width: 88 + 52 * v,
                height: 88 + 52 * v,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.success, width: 3)),
              ),
            ),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 650),
            curve: Curves.elasticOut,
            builder: (context, v, _) => Transform.scale(scale: v.clamp(0.0, 1.2), child: disc(v.clamp(0.0, 1.0))),
          ),
        ],
      ),
    );
  }
}
