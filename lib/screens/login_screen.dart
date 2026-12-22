import 'package:flutter/material.dart';

import 'gate_screen.dart';
import 'register_screen.dart';

import '../config/theme.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../widgets/notify.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      await ApiService.instance.signIn(_email.text, _password.text);
      // The token is only useful once we know who the device belongs to.
      await PushService.instance.init();
      if (!mounted) return;
      // Through the gate: a rider whose application is still pending
      // belongs on the onboarding screen, not on a dispatch screen that
      // refuses every button they press.
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const GateScreen()));
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Container(
                    height: 72,
                    width: 72,
                    decoration: BoxDecoration(
                      color: RydaTheme.brand,
                      borderRadius: BorderRadius.circular(21),
                      boxShadow: [
                        BoxShadow(
                          color: RydaTheme.brand.withValues(alpha: .34),
                          blurRadius: 22,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.pedal_bike_rounded,
                        color: Colors.white, size: 36),
                  ),
                  const SizedBox(height: 26),
                  Text('Welcome back',
                      style:
                          RydaTheme.display.copyWith(color: context.foreground)),
                  const SizedBox(height: 6),
                  Text('Sign in to start delivering',
                      style: RydaTheme.body.copyWith(color: context.subtle)),
                  const SizedBox(height: 34),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                    ),
                    validator: (v) => (v == null || !v.contains('@'))
                        ? 'Enter your email address'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon:
                          const Icon(Icons.lock_outline_rounded, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) => (v == null || v.isEmpty)
                        ? 'Enter your password'
                        : null,
                  ),
                  const SizedBox(height: 26),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Text('Sign in'),
                  ),
                  const SizedBox(height: 14),
                  // Riders can now apply themselves as well as being
                  // created by the logistics team, so the old "use the
                  // account we made you" line was turning applicants
                  // away at the door.
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const RegisterScreen())),
                    child: const Text("New rider? Create an account"),
                  ),
                  Text(
                    'Already have an account from the logistics team? '
                    'Just sign in above.',
                    textAlign: TextAlign.center,
                    style: RydaTheme.caption.copyWith(color: context.subtle),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
