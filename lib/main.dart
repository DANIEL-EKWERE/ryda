import 'package:flutter/material.dart';

import 'config/theme.dart';
import 'screens/gate_screen.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';
import 'services/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Awaited, but it never throws: if Firebase is not configured for this
  // package yet the app simply runs without push and relies on polling.
  await PushService.instance.init();
  runApp(const RydaApp());
}

class RydaApp extends StatelessWidget {
  const RydaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ryda',
      debugShowCheckedModeBanner: false,
      theme: RydaTheme.light(),
      darkTheme: RydaTheme.dark(),
      // Follows the phone. A rider finishing a shift after dark should not
      // be handed a white screen.
      themeMode: ThemeMode.system,
      home: const _Launch(),
    );
  }
}

/// Decides between the login screen and the home screen once, at startup.
class _Launch extends StatelessWidget {
  const _Launch();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: ApiService.instance.isSignedIn,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Splash();
        }
        return snapshot.data == true
            ? const GateScreen()
            : const LoginScreen();
      },
    );
  }
}

/// Shown for the instant it takes to read the stored token. Branded rather
/// than a bare spinner, so a cold start looks intentional.
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 76,
                width: 76,
                decoration: BoxDecoration(
                  color: RydaTheme.brand,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(Icons.pedal_bike_rounded,
                    color: Colors.white, size: 38),
              ),
              const SizedBox(height: 20),
              Text('Ryda', style: RydaTheme.display),
            ],
          ),
        ),
      );
}
