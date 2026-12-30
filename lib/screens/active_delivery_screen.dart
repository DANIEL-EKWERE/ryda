import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/theme.dart';
import '../widgets/delivery_countdown.dart';
import '../models/delivery.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/notify.dart';
import '../widgets/ui.dart';
import 'completion_screen.dart';

/// Screen 3. The job in hand, and the one action that moves it forward.
///
/// Only ever shows a single primary button. A rider glancing at a phone at
/// the roadside should not have to choose between four things; the stage
/// decides what the button is.
class ActiveDeliveryScreen extends StatefulWidget {
  final Delivery delivery;

  const ActiveDeliveryScreen({super.key, required this.delivery});

  @override
  State<ActiveDeliveryScreen> createState() => _ActiveDeliveryScreenState();
}

class _ActiveDeliveryScreenState extends State<ActiveDeliveryScreen> {
  late Delivery _delivery = widget.delivery;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Carrying a job is the only time we track, so make sure it is running
    // even if the app was restarted mid-delivery.
    if (!_delivery.isFinished) LocationService.instance.start();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final latest = await ApiService.instance.active();
      if (!mounted || latest == null) return;
      setState(() => _delivery = latest);
    } catch (_) {
      // Keep showing what we have; this screen must work on a bad signal.
    }
  }

  Future<void> _run(Future<Delivery> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() => _delivery = updated);
      Notify.success(context, done);
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _call() async {
    final phone = _delivery.customerPhone;
    if (phone == null || phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      await launchUrl(uri);
    } catch (_) {
      if (mounted) {
        Notify.error(context,
            const ApiException('Could not open the dialler.'));
      }
    }
  }

  Future<void> _navigate() async {
    final lat = _delivery.latitude;
    final lng = _delivery.longitude;
    final query = (lat != null && lng != null)
        ? '$lat,$lng'
        : Uri.encodeComponent(
            _delivery.deliveryAddress ?? _delivery.deliveryArea ?? '');
    if (query.isEmpty) {
      Notify.error(context,
          const ApiException('No location saved for this delivery.'));
      return;
    }
    // Hands off to whatever maps app the rider actually uses rather than
    // embedding a map they would have to learn.
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$query');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        Notify.error(
            context, const ApiException('Could not open a maps app.'));
      }
    }
  }

  Future<void> _completeWithCode() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _CodeDialog(),
    );
    if (code == null || code.isEmpty) return;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated =
          await ApiService.instance.confirmDelivery(_delivery.id, code);
      LocationService.instance.stop();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => CompletionScreen(delivery: updated)));
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reportProblem() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _ProblemDialog(),
    );
    if (reason == null || reason.trim().isEmpty) return;
    await _run(
        () => ApiService.instance.reportFailure(_delivery.id, reason.trim()),
        'Reported. The logistics team has been told.');
    LocationService.instance.stop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_delivery.title),
        actions: [
          // In the bar rather than down the page: the time left is the one
          // thing a rider should not have to scroll for.
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: DeliveryCountdown(due: _delivery.deliverBy),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Report a problem',
            icon: const Icon(Icons.report_problem_outlined),
            onPressed: _busy ? null : _reportProblem,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: RydaTheme.brand,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 100),
          children: [
            _stages(),
            const SizedBox(height: 14),
            _destinationCard(),
            const SizedBox(height: 14),
            _itemsCard(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: _primaryAction(),
        ),
      ),
    );
  }

  Widget _primaryAction() {
    if (_delivery.isAssigned) {
      return FilledButton.icon(
        onPressed: _busy
            ? null
            : () => _run(
                () => ApiService.instance.confirmPickup(_delivery.id),
                'Picked up. Drive safely.'),
        icon: const Icon(Icons.inventory_rounded),
        label: const Text('I have collected the order'),
      );
    }
    if (_delivery.isInTransit) {
      return FilledButton.icon(
        onPressed: _busy ? null : _completeWithCode,
        icon: const Icon(Icons.check_circle_rounded),
        label: const Text('Confirm delivery'),
      );
    }
    return FilledButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Done'),
    );
  }

  Widget _stages() {
    const stages = ['Assigned', 'Collected', 'Delivered'];
    final reached = _delivery.isAssigned
        ? 0
        : _delivery.isInTransit
            ? 1
            : 2;
    return RCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: Row(
        children: List.generate(stages.length * 2 - 1, (i) {
          if (i.isOdd) {
            final done = reached > i ~/ 2;
            return Expanded(
              child: Container(
                height: 3,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: done ? RydaTheme.brand : context.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            );
          }
          final index = i ~/ 2;
          final done = index <= reached;
          final current = index == reached && !_delivery.isFinished;
          return Column(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              height: 30,
              width: 30,
              decoration: BoxDecoration(
                color: done ? RydaTheme.brand : context.hairline,
                shape: BoxShape.circle,
                boxShadow: current
                    ? [
                        BoxShadow(
                          color: RydaTheme.brand.withValues(alpha: .35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        )
                      ]
                    : null,
              ),
              child: Icon(
                done ? Icons.check_rounded : Icons.circle_outlined,
                size: 15,
                color: done ? Colors.white : context.subtle,
              ),
            ),
            const SizedBox(height: 8),
            Text(stages[index],
                style: RydaTheme.caption.copyWith(
                    fontSize: 11,
                    fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                    color: done ? context.foreground : context.subtle)),
          ]);
        }),
      ),
    );
  }

  Widget _destinationCard() => RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('DELIVER TO',
                style: RydaTheme.label.copyWith(color: context.subtle)),
            const SizedBox(height: 10),
            Text(_delivery.customerName ?? 'Customer',
                style: RydaTheme.title.copyWith(color: context.foreground)),
            const SizedBox(height: 6),
            Text(
              _delivery.deliveryAddress ??
                  _delivery.deliveryArea ??
                  'Address not available',
              style: RydaTheme.body.copyWith(color: context.subtle),
            ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _navigate,
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: const Text('Navigate'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _delivery.customerPhone == null ? null : _call,
                  icon: const Icon(Icons.call_rounded, size: 18),
                  label: const Text('Call'),
                ),
              ),
            ]),
          ],
        ),
      );

  Widget _itemsCard() => RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text('WHAT YOU ARE CARRYING',
                  style: RydaTheme.label.copyWith(color: context.subtle)),
              const Spacer(),
              RPill('${_delivery.itemCount}', colour: RydaTheme.brand),
            ]),
            const SizedBox(height: 14),
            if (_delivery.items.isEmpty)
              Text('Item list not available.',
                  style: RydaTheme.caption.copyWith(color: context.subtle))
            else
              ..._delivery.items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Container(
                        height: 6,
                        width: 6,
                        decoration: BoxDecoration(
                          color: RydaTheme.brand.withValues(alpha: .6),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(item.name,
                            style: RydaTheme.body
                                .copyWith(color: context.foreground)),
                      ),
                      Text(item.measure,
                          style: RydaTheme.caption
                              .copyWith(color: context.subtle)),
                    ]),
                  )),
          ],
        ),
      );
}

/// Proof of delivery: the customer reads a code off their own order screen.
class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Delivery code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ask the customer for the 4-digit code on their order screen, '
              'under "Out for delivery".',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 8),
            const Text(
              "If they can't find it, call the logistics desk -- they can "
              'read it out.',
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: RydaTheme.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 8),
              decoration: const InputDecoration(
                  counterText: '', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      );
}

class _ProblemDialog extends StatefulWidget {
  const _ProblemDialog();

  @override
  State<_ProblemDialog> createState() => _ProblemDialogState();
}

class _ProblemDialogState extends State<_ProblemDialog> {
  final _controller = TextEditingController();
  static const _reasons = [
    'Nobody at the address',
    'Customer not reachable',
    'Address could not be found',
    'Customer refused the order',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('What went wrong?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ..._reasons.map((r) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r, style: const TextStyle(fontSize: 14)),
                  onTap: () => Navigator.pop(context, r),
                )),
            const Divider(),
            TextField(
              controller: _controller,
              decoration: const InputDecoration(
                hintText: 'Something else',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Report'),
          ),
        ],
      );
}
