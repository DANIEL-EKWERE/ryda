import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../config/theme.dart';
import '../models/delivery.dart';
import '../services/api_service.dart';
import '../widgets/notify.dart';
import '../widgets/ui.dart';
import 'active_delivery_screen.dart';

/// Screen 2. The shared pool.
///
/// Several riders see the same list at the same time, so a job can vanish
/// between the list rendering and a thumb landing on it. That is expected,
/// not an error: losing the race is reported plainly and the list refreshes
/// rather than throwing up a failure.
class PoolScreen extends StatefulWidget {
  const PoolScreen({super.key});

  @override
  State<PoolScreen> createState() => _PoolScreenState();
}

class _PoolScreenState extends State<PoolScreen> {
  List<Delivery> _items = const [];
  String? _reason;
  bool _loading = true;
  int? _accepting;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(
        AppConfig.poolRefreshInterval, (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final result = await ApiService.instance.pool();
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _reason = result.reason;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (!quiet) Notify.error(context, e);
    }
  }

  Future<void> _accept(Delivery delivery) async {
    if (_accepting != null) return;
    setState(() => _accepting = delivery.id);
    try {
      final accepted = await ApiService.instance.accept(delivery.id);
      if (!mounted) return;
      Notify.success(context, 'Delivery ${accepted.reference} is yours');
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => ActiveDeliveryScreen(delivery: accepted)));
    } on ApiException catch (e) {
      if (!mounted) return;
      Notify.error(context, e);
      // Someone else was quicker. Normal in a shared pool -- refresh so the
      // list stops showing a job that no longer exists.
      if (e.isTaken) await _load(quiet: true);
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _accepting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Available'),
        actions: [
          if (!_loading && _items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Center(
                child: RPill('${_items.length} waiting',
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
                    itemCount: _items.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 14),
                    itemBuilder: (context, index) => _card(_items[index]),
                  ),
      ),
    );
  }

  Widget _empty() => REmptyState(
        svg: RIllustration.emptyPool(
            RydaTheme.brand, RydaTheme.brand.withValues(alpha: .10)),
        title: 'Nothing waiting',
        message: _reason ??
            'New deliveries appear here the moment an order is approved.',
      );

  Widget _card(Delivery delivery) {
    final busy = _accepting == delivery.id;
    return RCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(delivery.title,
                  style: RydaTheme.heading.copyWith(
                      fontSize: 18, color: context.foreground)),
            ),
            if (delivery.distanceKm != null)
              // Labelled "straight line" on purpose. It is not a road
              // distance and must never read like a promised travel time.
              RPill('${delivery.distanceKm} km straight line',
                  colour: context.subtle),
          ]),
          if (delivery.etaMinutes != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                // "Roughly" earns its place: this is a straight line read
                // as minutes, not a routed journey, and a rider who is
                // held to an exact number they were never given will stop
                // believing any of them.
                'Roughly ${delivery.etaMinutes} min away',
                style: RydaTheme.caption.copyWith(color: context.subtle),
              ),
            ),
          const SizedBox(height: 14),
          RDetail(
              icon: Icons.store_mall_directory_rounded,
              label: 'Collect from',
              value: 'JaraMarket hub'),
          RDetail(
              icon: Icons.place_rounded,
              label: 'Deliver to',
              value: delivery.deliveryArea ?? 'Area not set'),
          RDetail(
              icon: Icons.inventory_2_rounded,
              label: 'Items',
              value: '${delivery.itemCount} item(s)'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : () => _accept(delivery),
            child: busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.2, color: Colors.white))
                : const Text('Accept delivery'),
          ),
        ],
      ),
    );
  }
}
