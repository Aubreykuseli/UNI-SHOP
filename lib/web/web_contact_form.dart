import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/tokens.dart';
import '../core/ui/app_text_field.dart';
import '../core/ui/buttons.dart';
import '../core/ui/feedback.dart';
import '../core/utils/errors.dart';
import '../core/utils/validators.dart';

/// The Contact us form. Saves the message to the contact_messages table (see migration 0036).
class WebContactForm extends StatefulWidget {
  const WebContactForm({super.key});

  @override
  State<WebContactForm> createState() => _WebContactFormState();
}

class _WebContactFormState extends State<WebContactForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = Supabase.instance.client.auth.currentUser;
    if (user?.email != null) _email.text = user!.email!;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.from('contact_messages').insert({
        'name': _name.text.trim(),
        'email': _email.text.trim(),
        'subject': _subject.text.trim().isEmpty ? null : _subject.text.trim(),
        'message': _message.text.trim(),
      });
      if (!mounted) return;
      setState(() => _sent = true);
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'contact form');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reset() {
    _name.clear();
    _subject.clear();
    _message.clear();
    setState(() => _sent = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    if (_sent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Message sent', style: t.titleLarge),
          const SizedBox(height: Space.sm),
          Text('Thank you. We usually reply within two working days, to ${_email.text.trim()}.', style: t.bodyLarge?.copyWith(color: p.muted)),
          const SizedBox(height: Space.lg),
          AppButton(label: 'Send another message', variant: AppButtonVariant.outlined, expand: false, onPressed: _reset),
        ],
      );
    }
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Send us a message', style: t.titleLarge),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Your name',
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: 80,
            validator: (v) => Validators.required(v, 'Your name'),
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Email address',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: Validators.email,
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Subject (optional)',
            controller: _subject,
            textInputAction: TextInputAction.next,
            maxLength: 120,
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Message',
            controller: _message,
            minLines: 5,
            maxLines: 8,
            maxLength: 2000,
            validator: (v) => (v == null || v.trim().length < 10) ? 'Write at least 10 characters.' : null,
          ),
          if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
          const SizedBox(height: Space.lg),
          AppButton(label: 'Send message', loading: _busy, expand: false, onPressed: _send),
        ],
      ),
    );
  }
}
