import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../services/api_service.dart';
import 'home_screen.dart';
import 'onboarding_screen.dart';

/// Decides which screen a signed-in rider belongs on.
///
/// An unapproved rider used to land on the home screen, where every
/// action refuses them with "you are not verified" and nothing explains
/// what to do about it. Routing on the application's real state sends
/// them to the one screen where they can act.
///
/// The check is server-side on purpose: approval can be withdrawn while
/// the app is installed, so a local flag would keep a rejected rider
/// looking at the dispatch screen until they reinstalled.
class GateScreen extends StatefulWidget {
  const GateScreen({super.key});

  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  late Future<bool> _approved;

  @override
  void initState() {
    super.initState();
    _approved = _check();
  }

  Future<bool> _check() async {
    try {
      final status = await ApiService.instance.onboardingStatus();
      return status.isApproved && status.isVerified;
    } catch (_) {
      // Offline or the endpoint is unreachable: show the app rather than
      // trapping a working rider on an onboarding screen they have
      // already finished. Every job action is gated server-side anyway,
      // so this cannot let an unapproved rider take work.
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _approved,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
                child: CircularProgressIndicator(color: RydaTheme.brand)),
          );
        }
        return snapshot.data == true
            ? const HomeScreen()
            : const OnboardingScreen();
      },
    );
  }
}
