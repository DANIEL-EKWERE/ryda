import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../services/api_service.dart';
import '../widgets/notify.dart';
import 'gate_screen.dart';
import 'verify_email_screen.dart';

/// Rider sign-up.
///
/// Creates the account only. Nothing here can make a rider verified --
/// that is a reviewer's decision, and the account lands as a draft
/// application whichever way it was created. An admin creating a rider
/// from the dashboard produces exactly the same starting state, so there
/// is one review flow rather than two.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    for (final c in [_first, _last, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final codeSent = await ApiService.instance.register(
        firstname: _first.text,
        lastname: _last.text,
        email: _email.text,
        phone: _phone.text,
        password: _password.text,
      );
      if (!mounted) return;
      // Straight to the code, not back to sign-in: the account is
      // inactive until the email is confirmed, so sending them to a login
      // that cannot succeed yet is a dead end.
      final result = await Navigator.of(context).push<VerifyResult>(
        MaterialPageRoute(
          builder: (_) => VerifyEmailScreen(
              email: _email.text.trim(),
              codeSent: codeSent,
              password: _password.text),
        ),
      );
      if (!mounted) return;

      if (result == VerifyResult.signedIn) {
        // Confirmed and signed in, so neither this screen nor the login
        // behind it should remain in the stack.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const GateScreen()),
          (route) => false,
        );
        return;
      }

      Navigator.of(context).pop();
      if (result != VerifyResult.confirmed) {
        Notify.success(
            context,
            'Account created. Confirm the code we emailed you, then '
            'sign in.');
      }
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Become a rider')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 36),
            children: [
              Text('Create your account',
                  style: RydaTheme.display
                      .copyWith(fontSize: 22, color: context.foreground)),
              const SizedBox(height: 6),
              Text(
                'After this you will add your vehicle, licence and '
                'documents. A manager reviews them before you can take '
                'deliveries.',
                style:
                    RydaTheme.body.copyWith(fontSize: 13, color: context.subtle),
              ),
              const SizedBox(height: 22),
              _field(_first, 'First name'),
              _field(_last, 'Last name'),
              _field(_email, 'Email', keyboard: TextInputType.emailAddress,
                  validator: (v) {
                final value = (v ?? '').trim();
                if (value.isEmpty) return 'Required';
                // Deliberately loose: the address is confirmed by the OTP
                // that follows, so a strict pattern here only rejects
                // valid addresses it has not heard of.
                if (!value.contains('@') || !value.contains('.')) {
                  return 'Enter a valid email';
                }
                return null;
              }),
              _field(_phone, 'Phone number', keyboard: TextInputType.phone),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      icon: Icon(_obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 8)
                      ? 'At least 8 characters'
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Creating...' : 'Create account'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String label,
          {TextInputType? keyboard, String? Function(String?)? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboard,
          decoration: InputDecoration(labelText: label),
          validator: validator ??
              (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
        ),
      );
}
