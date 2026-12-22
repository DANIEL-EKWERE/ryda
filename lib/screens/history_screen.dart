import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/delivery.dart';
import '../services/api_service.dart';
import '../widgets/ui.dart';

/// Past deliveries. Riders ask "how many did I do today?" constantly, and
/// an answer they can see themselves saves a phone call to the desk.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Delivery> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await ApiService.instance.history();
      if (mounted) {
        setState(() {
          _items = items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final delivered =
        _items.where((d) => d.status == 'delivered').length;
    return Scaffold(
      appBar: AppBar(title: const Text('Past deliveries')),
      body: RefreshIndicator(
        color: RydaTheme.brand,
        onRefresh: _load,
        child: _loading
            ? ListView(
                padding: const EdgeInsets.all(18),
                children: const [RSkeletonCard()],
              )
            : _items.isEmpty
                ? ListView(children: [
                    REmptyState(
                      svg: RIllustration.emptyPool(RydaTheme.brand,
                          RydaTheme.brand.withValues(alpha: .10)),
                      title: 'Nothing yet',
                      message:
                          'Deliveries you complete will be listed here.',
                    )
                  ])
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
                    children: [
                      RCard(
                        child: Row(children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$delivered',
                                    style: RydaTheme.display.copyWith(
                                        color: RydaTheme.success)),
                                Text('completed',
                                    style: RydaTheme.caption
                                        .copyWith(color: context.subtle)),
                              ],
                            ),
                          ),
                          const Icon(Icons.verified_rounded,
                              color: RydaTheme.success, size: 30),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      ..._items.map(_row),
                    ],
                  ),
      ),
    );
  }

  Widget _row(Delivery delivery) {
    final failed = delivery.status == 'failed';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: (failed ? RydaTheme.danger : RydaTheme.success)
                  .withValues(alpha: .12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
                failed ? Icons.close_rounded : Icons.check_rounded,
                size: 19,
                color: failed ? RydaTheme.danger : RydaTheme.success),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(delivery.reference,
                    style: RydaTheme.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: context.foreground)),
                const SizedBox(height: 2),
                Text(
                    failed
                        ? (delivery.failureReason ?? 'Could not be delivered')
                        : (delivery.deliveryArea ?? ''),
                    style: RydaTheme.caption.copyWith(color: context.subtle),
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
