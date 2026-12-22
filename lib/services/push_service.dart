import 'dart:developer' as dev;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';

/// Push notifications, wired so their absence cannot break the app.
///
/// Every call here is wrapped: until `google-services.json` is added for
/// this package, `Firebase.initializeApp()` throws, and a rider must still
/// be able to sign in and work. Push is an accelerator for the 20-second
/// poll the app already does, never the thing the app depends on — a job
/// must never be missed because a notification was dropped.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _ready = false;
  String? _token;

  /// True once Firebase is configured and permission granted.
  bool get isReady => _ready;

  Future<void> init() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      // No Firebase config for this app yet. Expected until the Android app
      // is registered in the JaraMarket Firebase project.
      dev.log('Push disabled: Firebase not configured ($e)',
          name: 'PushService');
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        dev.log('Push permission denied', name: 'PushService');
        return;
      }

      // Show a banner even while the app is open: a rider staring at the
      // pool should still see "your delivery was reassigned".
      await messaging.setForegroundNotificationPresentationOptions(
          alert: true, badge: true, sound: true);

      // register()/onRegistered replaced getToken()/onTokenRefresh in
      // firebase_messaging 17. The id arrives on the stream rather than as
      // a return value, so subscribe BEFORE registering or the first one
      // is missed.
      messaging.onRegistered.listen((id) {
        _token = id;
        _register(id);
      });
      await messaging.register();

      _ready = true;
    } catch (e) {
      dev.log('Push setup failed: $e', name: 'PushService');
    }
  }

  Future<void> _register(String? token) async {
    if (token == null || token.isEmpty) return;
    try {
      await ApiService.instance.registerPushToken(token);
    } catch (e) {
      // Not fatal: the app polls regardless.
      dev.log('Could not register push token: $e', name: 'PushService');
    }
  }

  /// Calls [onMessage] when a push arrives while the app is open, so the
  /// current screen can refresh itself immediately instead of waiting for
  /// its next poll.
  void listenInForeground(void Function(RemoteMessage) onMessage) {
    if (!_ready) return;
    try {
      FirebaseMessaging.onMessage.listen(onMessage);
    } catch (e) {
      dev.log('Foreground listener failed: $e', name: 'PushService');
    }
  }

  /// Clears the token on sign-out so a shared handset does not keep
  /// receiving the previous rider's job alerts.
  Future<void> clear() async {
    if (!_ready) return;
    try {
      await FirebaseMessaging.instance.unregister();
      _token = null;
    } catch (e) {
      dev.log('Could not clear push token: $e', name: 'PushService');
    }
  }

  @visibleForTesting
  String? get token => _token;
}
