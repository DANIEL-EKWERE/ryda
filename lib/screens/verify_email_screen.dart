import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../widgets/notify.dart';

/// How verification ended. The screen reports; the caller navigates.
enum VerifyResult {
  /// Confirmed and signed in -- go to the gate.
  signedIn,

  /// Confirmed, but not signed in. Sign-in will now work.
  confirmed,
}

/// The step between creating an account and being able to sign in.
///
/// Registration leaves the account inactive and emails a code. Without
/// somewhere to type that code a new rider is simply stuck: sign-in
/// answers "Account is not active. Please verify your email." and the app
/// offers no way to do it.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen(
      {super.key, required this.email, this.codeSent = true, this.password});

  final String email;

  /// Supplied when we arrive straight from sign-up, so a rider who has
  /// just typed their password twice is not sent to a login form to type
  /// it a third time. Null when this screen is reached any other way, and
  /// then confirming simply returns to sign-in.
  final String? password;

  /// False when the server could not send the code at sign-up. Waiting
  /// for a mail that was never sent is the one thing this screen must
  /// not let a rider do.
  final bool codeSent;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _resending = false;

  /// The code expires in 15 minutes; the countdown stops people hammering
  /// resend and tells them the wait is finite.
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    setState(() => _cooldown = 45);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.length < 4) {
      Notify.error(context, const ApiException('Enter the 4-digit code.'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ApiService.instance.verifyEmail(widget.email, code);
      if (!mounted) return;

      final password = widget.password;
      if (password == null || password.isEmpty) {
        Notify.success(context, 'Email confirmed. Sign in to continue.');
        Navigator.of(context).pop(VerifyResult.confirmed);
        return;
      }

      // Straight in. If this fails for any reason the account is still
      // confirmed, so fall back to sign-in rather than showing an error
      // over something that worked.
      try {
        await ApiService.instance.signIn(widget.email, password);
        await PushService.instance.init();
        if (!mounted) return;
        Navigator.of(context).pop(VerifyResult.signedIn);
      } catch (_) {
        if (!mounted) return;
        Notify.success(context, 'Email confirmed. Sign in to continue.');
        Navigator.of(context).pop(VerifyResult.confirmed);
      }
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      await ApiService.instance.resendVerificationCode(widget.email);
      if (!mounted) return;
      Notify.success(context, 'We sent another code to ${widget.email}.');
      _startCooldown();
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm your email')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 36),
          children: [
            Text('Enter the code',
                style: RydaTheme.display
                    .copyWith(fontSize: 22, color: context.foreground)),
            const SizedBox(height: 8),
            Text(
              widget.codeSent
                  ? 'We sent a 4-digit code to ${widget.email}. It expires '
                      'in 15 minutes.'
                  : 'Your account is ready, but we could not send the code '
                      'to ${widget.email} just now. Tap resend below.',
              style: TextStyle(
                  fontSize: 14, height: 1.45, color: context.subtle),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 4,
              autofocus: widget.codeSent,
              style: const TextStyle(
                  fontSize: 28, letterSpacing: 14, fontWeight: FontWeight.w700),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                counterText: '',
                hintText: '0000',
              ),
              onSubmitted: (_) => _busy ? null : _submit(),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Confirming...' : 'Confirm email'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: (_resending || _cooldown > 0) ? null : _resend,
              child: Text(_cooldown > 0
                  ? 'Resend code in ${_cooldown}s'
                  : (_resending ? 'Sending...' : 'Resend code')),
            ),
          ],
        ),
      ),
    );
  }
}
