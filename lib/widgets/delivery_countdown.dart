import 'dart:async';

import 'package:flutter/material.dart';

import '../config/theme.dart';

/// Time left on a delivery, as a live badge.
///
/// Anchored to the server's deadline, exactly like the vendor app's: it
/// ticks once a second purely to repaint, and every reading is
/// `due - now`. Nothing about the remaining time is stored on the phone.
///
/// That is what makes it survive the app being killed. A timer that
/// counted a stored number down would restart from full on every launch,
/// and pause for however long the app was closed -- so a rider could stop
/// the clock by force-quitting, and an hour away from the app would cost
/// them nothing.
class DeliveryCountdown extends StatefulWidget {
  const DeliveryCountdown({super.key, required this.due, this.compact = false});

  final DateTime? due;

  /// Smaller, for list rows rather than the active-delivery header.
  final bool compact;

  @override
  State<DeliveryCountdown> createState() => _DeliveryCountdownState();
}

class _DeliveryCountdownState extends State<DeliveryCountdown> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final due = widget.due;
    if (due == null) return const SizedBox.shrink();

    final left = due.difference(DateTime.now());
    final over = left.inSeconds <= 0;
    final colour = over
        ? RydaTheme.danger
        : left.inMinutes < 5
            ? const Color(0xFFB07400)
            : RydaTheme.success;

    // Shown as total minutes, not hours: a rider reads "08:20 left" faster
    // than "0:08:20", and the window is well under an hour.
    final absolute = left.isNegative ? -left : left;
    final mm = absolute.inMinutes.toString().padLeft(2, '0');
    final ss = (absolute.inSeconds % 60).toString().padLeft(2, '0');

    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 8 : 10,
          vertical: widget.compact ? 2 : 5),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colour.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(over ? Icons.warning_amber_rounded : Icons.timer_outlined,
              size: widget.compact ? 12 : 15, color: colour),
          SizedBox(width: widget.compact ? 3 : 5),
          Text(
            // Keeps counting once it is late, so a rider can see how far
            // over they are rather than a frozen "Time up".
            over ? '$mm:$ss over' : '$mm:$ss left',
            style: TextStyle(
              fontSize: widget.compact ? 11 : 13,
              fontWeight: FontWeight.w700,
              color: colour,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
