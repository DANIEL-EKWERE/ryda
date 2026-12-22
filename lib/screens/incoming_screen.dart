import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../config/theme.dart';
import '../models/incoming_order.dart';
import '../services/api_service.dart';
import '../widgets/notify.dart';
import '../widgets/ui.dart';

/// Orders on their way to becoming jobs.
///
/// Riders used to learn about an order only at the instant it became
/// claimable, which meant starting the journey from wherever they happened
/// to be. This screen shows the same order being placed and shopped for, so
/// a rider can already be near the area when it opens.
///
/// Nothing here is claimable on purpose. The one button is Pass, and
/// Accept lives on the pool screen alone -- if a rider could act on an
/// order from here, the two lists would be racing for the same job.
class IncomingScreen extends StatefulWidget {
  const IncomingScreen({super.key});

  @override
  State<IncomingScreen> createState() => _IncomingScreenState();
}

class _IncomingScreenState extends State<IncomingScreen> {
  List<IncomingOrder> _items = const [];
  bool _loading = true;
  int? _passing;
  Timer? _refresh;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(
        AppConfig.poolRefreshInterval, (_) => _load(quiet: true));
    // The countdowns are computed from timestamps, so the widget must be
    // rebuilt for them to move. A minute is the right granularity: the
    // labels read "in 38 min", so a per-second rebuild would burn battery
    // redrawing identical text.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final items = await ApiService.instance.incoming();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (!quiet) Notify.error(context, e);
    }
  }

  Future<void> _pass(IncomingOrder order) async {
    if (_passing != null) return;
    setState(() => _passing = order.orderId);
    try {
      await ApiService.instance.passIncoming(order.orderId);
      if (!mounted) return;
      // Drop it locally rather than refetching: the rider gets immediate
      // feedback, and the next poll confirms it.
      setState(() => _items = _items
          .where((candidate) => candidate.orderId != order.orderId)
          .toList());
      Notify.success(context, '${order.reference} hidden from your list');
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _passing = null);
    }
  }

  /// "in 38 min" / "in 1h 20m" / "due now".
  String _countdown(Duration remaining) {
    if (remaining.isNegative) return 'due now';
    final minutes = remaining.inMinutes;
    if (minutes < 60) return 'in ${minutes < 1 ? 1 : minutes} min';
    final hours = remaining.inHours;
    return 'in ${hours}h ${minutes - hours * 60}m';
  }

  String _clock(DateTime when) {
    final hour = when.hour.toString().padLeft(2, '0');
    final minute = when.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Incoming'),
        actions: [
          if (!_loading && _items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Center(
                child: RPill('${_items.length} coming',
                    colour: RydaTheme.brand),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: RydaTheme.brand,
        onRefresh: _load,
        child: _loading
            ? ListView(
                padding: const EdgeInsets.all(18),
                children: const [
                  RSkeletonCard(),
                  SizedBox(height: 14),
                  RSkeletonCard(),
                ],
              )
            : _items.isEmpty
                ? ListView(children: [_empty()])
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
                    itemCount: _items.length + 1,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 14),
                    itemBuilder: (context, index) => index == 0
                        ? _banner()
                        : _card(_items[index - 1]),
                  ),
      ),
    );
  }

  Widget _banner() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: RydaTheme.brand.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Icon(Icons.visibility_rounded, size: 18, color: RydaTheme.brand),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'These are not yours yet. Head towards the area if you like '
              'them, and accept on Available once approved.',
              style: RydaTheme.body
                  .copyWith(fontSize: 12, color: context.subtle),
            ),
          ),
        ]),
      );

  Widget _empty() => REmptyState(
        svg: RIllustration.emptyPool(
            RydaTheme.brand, RydaTheme.brand.withValues(alpha: .10)),
        title: 'Nothing on the way',
        message: 'Orders appear here as soon as a customer places one, '
            'well before they are ready to collect.',
      );

  Widget _card(IncomingOrder order) {
    final busy = _passing == order.orderId;
    final remaining = order.timeUntilReady;

    return RCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(order.reference,
                  style: RydaTheme.heading
                      .copyWith(fontSize: 18, color: context.foreground)),
            ),
            RPill(order.stage, colour: context.subtle),
          ]),
          const SizedBox(height: 14),
          RDetail(
              icon: Icons.place_rounded,
              label: 'Deliver to',
              value: order.deliveryArea ?? 'Area not set'),
          RDetail(
              icon: Icons.inventory_2_rounded,
              label: 'Items',
              value: '${order.itemCount} item(s)'),
          // Before any vendor commits to a time there is no estimate to
          // show, so the rider gets the placed time and judges for
          // themselves. Inventing a countdown here would be a guess
          // presented as a fact.
          if (order.placedAt != null)
            RDetail(
                icon: Icons.schedule_rounded,
                label: 'Placed at',
                value: _clock(order.placedAt!)),
          if (remaining != null)
            RDetail(
                icon: order.isOverdue
                    ? Icons.warning_amber_rounded
                    : Icons.timer_outlined,
                label: 'Ready at hub',
                value: '${_clock(order.readyEstimateAt!)} '
                    '(${_countdown(remaining)})'),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: busy ? null : () => _pass(order),
            child: busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2))
                : const Text('Pass'),
          ),
        ],
      ),
    );
  }
}
