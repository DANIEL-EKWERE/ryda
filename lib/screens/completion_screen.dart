import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/delivery.dart';
import '../widgets/ui.dart';
import 'home_screen.dart';

/// Screen 4. Confirmation, then straight back to work.
///
/// Deliberately a full screen rather than a toast: handing over goods is the
/// moment a rider most needs unambiguous confirmation that the job is closed
/// and nothing further is expected of them.
class CompletionScreen extends StatelessWidget {
  final Delivery delivery;

  const CompletionScreen({super.key, required this.delivery});

  String _time(DateTime? value) {
    if (value == null) return '--';
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _duration() {
    final start = delivery.assignedAt;
    final end = delivery.deliveredAt;
    if (start == null || end == null) return '--';
    final minutes = end.difference(start).inMinutes;
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60}h ${minutes % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: RIllustration(
                  RIllustration.delivered(RydaTheme.success,
                      RydaTheme.success.withValues(alpha: .12)),
                  size: 160,
                ),
              ),
              const SizedBox(height: 22),
              Text('Delivered',
                  textAlign: TextAlign.center,
                  style: RydaTheme.display.copyWith(color: context.foreground)),
              const SizedBox(height: 8),
              Text(delivery.reference,
                  textAlign: TextAlign.center,
                  style: RydaTheme.body.copyWith(color: context.subtle)),
              const SizedBox(height: 30),
              RCard(
                child: Column(children: [
                  _row(context, 'Completed at', _time(delivery.deliveredAt)),
                  const SizedBox(height: 14),
                  _row(context, 'Time taken', _duration()),
                  const SizedBox(height: 14),
                  _row(context, 'Items carried',
                      '${delivery.itemCount} item(s)'),
                ]),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const HomeScreen()),
                  (_) => false,
                ),
                child: const Text('Back to deliveries'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: RydaTheme.body.copyWith(color: context.subtle)),
          Text(value,
              style: RydaTheme.heading.copyWith(color: context.foreground)),
        ],
      );
}
