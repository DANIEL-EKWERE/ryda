import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../widgets/delivery_countdown.dart';
import '../models/delivery.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/push_service.dart';
import '../widgets/notify.dart';
import '../widgets/ui.dart';
import 'active_delivery_screen.dart';
import 'incoming_screen.dart';
import 'history_screen.dart';
import 'login_screen.dart';
import 'pool_screen.dart';

/// Screen 1. Who the rider is, whether they're working, and what's next.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  RiderSnapshot? _snapshot;
  String? _loadError;
  bool _loading = true;
  bool _toggling = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _poll =
        Timer.periodic(const Duration(seconds: 20), (_) => _load(quiet: true));
    // Push is an accelerator, not a dependency: it shortens the wait for a
    // change the poll above would find anyway.
    PushService.instance.listenInForeground((_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the background is exactly when a rider's idea of the
    // world is most likely to be stale.
    if (state == AppLifecycleState.resumed) _load(quiet: true);
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final snapshot = await ApiService.instance.me();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loadError = null;
        _loading = false;
      });
      _syncTracking(snapshot);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!quiet) {
          _loadError =
              e is ApiException ? e.message : 'Could not load your details.';
        }
      });
    }
  }

  /// Tracking follows the job, not the toggle: it starts when a delivery is
  /// in hand and stops the moment it isn't.
  void _syncTracking(RiderSnapshot snapshot) {
    final carrying =
        snapshot.activeDelivery != null && !snapshot.activeDelivery!.isFinished;
    if (carrying && !LocationService.instance.isTracking) {
      LocationService.instance.start();
    } else if (!carrying && LocationService.instance.isTracking) {
      LocationService.instance.stop();
    }
  }

  Future<void> _toggleOnline(bool value) async {
    if (_toggling) return;
    HapticFeedback.mediumImpact();
    setState(() => _toggling = true);
    try {
      // Ask for location when going online, not at launch: the request makes
      // sense to a rider at the moment it is about to be used.
      if (value) await LocationService.instance.ensurePermission();
      await ApiService.instance.setOnline(value);
      await _load(quiet: true);
      if (mounted) {
        Notify.success(context, value ? "You're online" : "You're offline");
      }
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  Future<void> _signOut() async {
    // Confirm first: this is a single icon in the app bar, and a rider who
    // taps it by mistake mid-shift loses their session and has to find a
    // password at the roadside. Worse, an active delivery stops reporting
    // its position the moment tracking stops.
    final carrying = _snapshot?.activeDelivery != null &&
        !_snapshot!.activeDelivery!.isFinished;
    final leaving = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: Text(
          carrying
              ? "You're still carrying a delivery. Logging out stops your "
                  'location updating and the team will lose sight of you.'
              : "You'll need your email and password to sign back in.",
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay signed in'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: RydaTheme.danger),
            child: const Text('Log out',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (leaving != true) return;

    LocationService.instance.stop();
    // Handsets get shared between riders; leaving the token behind would
    // send the next shift's alerts to the wrong person.
    await PushService.instance.clear();
    await ApiService.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: RydaTheme.brand,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
            children: [
              _header(snapshot),
              const SizedBox(height: 22),
              if (_loading && snapshot == null) ...[
                const RSkeletonCard(),
                const SizedBox(height: 14),
                const RSkeletonCard(),
              ] else ...[
                if (_loadError != null) ...[
                  _errorCard(_loadError!),
                  const SizedBox(height: 14),
                ],
                if (snapshot != null) ...[
                  _dutyCard(snapshot),
                  const SizedBox(height: 14),
                  if (snapshot.activeDelivery != null)
                    _activeCard(snapshot.activeDelivery!)
                  else
                    _poolCard(snapshot),
                  const SizedBox(height: 14),
                  _incomingLink(),
                  const SizedBox(height: 14),
                  _historyLink(),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(RiderSnapshot? snapshot) {
    final name = snapshot?.profile.name ?? '';
    return Row(
      children: [
        Container(
          height: 46,
          width: 46,
          decoration: BoxDecoration(
            color: RydaTheme.brand,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.pedal_bike_rounded,
              color: Colors.white, size: 24),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ryda',
                  style: RydaTheme.title.copyWith(color: context.foreground)),
              Text(name.isEmpty ? 'JaraMarket deliveries' : name,
                  style: RydaTheme.caption.copyWith(color: context.subtle),
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Sign out',
          icon: Icon(Icons.logout_rounded, color: context.subtle, size: 22),
          onPressed: _signOut,
        ),
      ],
    );
  }

  Widget _errorCard(String message) => RCard(
        child: Row(children: [
          const Icon(Icons.wifi_off_rounded, color: RydaTheme.danger, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message,
                style: RydaTheme.body.copyWith(color: context.foreground)),
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ]),
      );

  /// The duty card is the loud one: a rider's first question every morning
  /// is "am I on?", and it should be answerable from across a room.
  Widget _dutyCard(RiderSnapshot snapshot) {
    final profile = snapshot.profile;

    if (!profile.isVerified) {
      return RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const RPill('Pending', colour: RydaTheme.warning,
                  icon: Icons.schedule_rounded),
              const Spacer(),
              Icon(Icons.badge_outlined, color: context.subtle, size: 20),
            ]),
            const SizedBox(height: 14),
            Text('Waiting for verification',
                style: RydaTheme.heading.copyWith(color: context.foreground)),
            const SizedBox(height: 6),
            Text(
              'The logistics team needs to approve your account before you '
              'can go online and take deliveries.',
              style: RydaTheme.body.copyWith(color: context.subtle),
            ),
          ],
        ),
      );
    }

    if (profile.isOnline) {
      return RBrandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    height: 7,
                    width: 7,
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text('ONLINE',
                      style: RydaTheme.label.copyWith(color: Colors.white)),
                ]),
              ),
              const Spacer(),
              Switch(
                value: true,
                activeThumbColor: Colors.white,
                activeTrackColor: Colors.white.withValues(alpha: .35),
                onChanged: _toggling ? null : _toggleOnline,
              ),
            ]),
            const SizedBox(height: 12),
            Text("You're taking deliveries",
                style: RydaTheme.display.copyWith(
                    color: Colors.white, fontSize: 24)),
            const SizedBox(height: 4),
            Text(profile.vehicleType,
                style: RydaTheme.caption
                    .copyWith(color: Colors.white.withValues(alpha: .85))),
          ],
        ),
      );
    }

    return RCard(
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const RPill('Offline', colour: RydaTheme.muted),
              const SizedBox(height: 12),
              Text('Go online to work',
                  style: RydaTheme.heading.copyWith(color: context.foreground)),
              const SizedBox(height: 4),
              Text('You will not be offered deliveries while offline.',
                  style: RydaTheme.caption.copyWith(color: context.subtle)),
            ],
          ),
        ),
        Switch(
          value: false,
          activeThumbColor: RydaTheme.success,
          onChanged: _toggling ? null : _toggleOnline,
        ),
      ]),
    );
  }

  Widget _activeCard(Delivery delivery) => RCard(
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ActiveDeliveryScreen(delivery: delivery)));
          _load(quiet: true);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              RPill(delivery.nextAction,
                  colour: delivery.isInTransit
                      ? RydaTheme.info
                      : RydaTheme.warning),
              const SizedBox(width: 8),
              DeliveryCountdown(due: delivery.deliverBy, compact: true),
              const Spacer(),
              Icon(Icons.chevron_right_rounded, color: context.subtle),
            ]),
            const SizedBox(height: 16),
            Text(delivery.title,
                style: RydaTheme.display
                    .copyWith(fontSize: 24, color: context.foreground)),
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.place_rounded, size: 15, color: context.subtle),
              const SizedBox(width: 6),
              Expanded(
                child: Text(delivery.deliveryArea ?? 'Destination not set',
                    style: RydaTheme.body.copyWith(color: context.subtle),
                    overflow: TextOverflow.ellipsis),
              ),
            ]),
            if (delivery.distanceSummary != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.near_me_rounded, size: 15, color: context.subtle),
                const SizedBox(width: 6),
                Text(delivery.distanceSummary!,
                    style: RydaTheme.caption.copyWith(color: context.subtle)),
              ]),
            ],
          ],
        ),
      );

  Widget _poolCard(RiderSnapshot snapshot) {
    final count = snapshot.availableCount;
    return RCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              height: 44,
              width: 44,
              decoration: BoxDecoration(
                color: RydaTheme.brand.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.inventory_2_rounded,
                  color: RydaTheme.brand, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$count',
                      style: RydaTheme.display
                          .copyWith(fontSize: 26, color: context.foreground)),
                  Text(count == 1 ? 'delivery waiting' : 'deliveries waiting',
                      style: RydaTheme.caption.copyWith(color: context.subtle)),
                ],
              ),
            ),
          ]),
          if (!snapshot.canAccept && snapshot.blockedReason != null) ...[
            const SizedBox(height: 14),
            Text(snapshot.blockedReason!,
                style: RydaTheme.caption.copyWith(color: context.subtle)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: snapshot.canAccept
                ? () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const PoolScreen()));
                    _load(quiet: true);
                  }
                : null,
            child: const Text('Browse deliveries'),
          ),
        ],
      ),
    );
  }

  /// Deliberately NOT gated on canAccept, unlike "Browse deliveries".
  /// A rider who is offline or already carrying something still benefits
  /// from seeing what is coming -- that is often what decides them to come
  /// back online, and nothing on that screen can be acted on anyway.
  Widget _incomingLink() => RCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        onTap: () async {
          await Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const IncomingScreen()));
          _load(quiet: true);
        },
        child: Row(children: [
          Icon(Icons.radar_rounded, size: 20, color: RydaTheme.brand),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Incoming orders',
                    style: RydaTheme.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.foreground)),
                Text('See orders before they are ready',
                    style: RydaTheme.caption.copyWith(color: context.subtle)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.subtle),
        ]),
      );

  Widget _historyLink() => RCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
        child: Row(children: [
          Icon(Icons.history_rounded, size: 20, color: context.subtle),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Past deliveries',
                style: RydaTheme.body.copyWith(
                    fontWeight: FontWeight.w600, color: context.foreground)),
          ),
          Icon(Icons.chevron_right_rounded, color: context.subtle),
        ]),
      );
}
