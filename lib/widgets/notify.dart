import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../services/api_service.dart';

/// One place that decides what a rider is told when something fails.
///
/// Takes the exception, not a string, so no call site can accidentally
/// interpolate a response body or a stack trace into a message.
class Notify {
  Notify._();

  static void error(BuildContext context, Object? error) {
    HapticFeedback.heavyImpact();
    final message = error is ApiException
        ? error.message
        : 'Something went wrong. Please try again.';
    _show(context, message, RydaTheme.danger, Icons.error_outline_rounded);
  }

  static void success(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    _show(context, message, RydaTheme.success, Icons.check_circle_rounded);
  }

  static void _show(
      BuildContext context, String message, Color colour, IconData icon) {
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      content: Row(children: [
        Container(
          height: 28,
          width: 28,
          decoration: BoxDecoration(
            color: colour.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: colour, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(message,
              style: const TextStyle(
                  color: Colors.white, fontSize: 14, height: 1.35)),
        ),
      ]),
    ));
  }
}
