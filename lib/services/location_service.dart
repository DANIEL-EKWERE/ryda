import 'dart:async';
import 'dart:developer' as dev;

import 'package:geolocator/geolocator.dart';

import '../config/app_config.dart';
import 'api_service.dart';

/// Reports where the rider is, but only while they are carrying a job.
///
/// Tracking is tied to an active delivery rather than to being online, for
/// three reasons: it is the only period the business actually needs a
/// position for, it is far easier to explain to a rider, and it keeps an
/// eight-hour shift from costing them a battery and a data bundle.
///
/// Nothing here throws. A rider walking into a basement must not see an
/// error; the dashboard simply shows their last known fix and how old it is.
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  Timer? _timer;
  bool _sending = false;

  bool get isTracking => _timer != null;

  /// Asks for permission, explaining nothing -- the caller should have done
  /// that already. Returns false if we may not use location.
  Future<bool> ensurePermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (e) {
      dev.log('permission check failed: $e', name: 'LocationService');
      return false;
    }
  }

  Future<void> start() async {
    if (_timer != null) return;
    if (!await ensurePermission()) return;

    // Send one immediately so the dashboard isn't blank for the first
    // interval after a rider accepts a job.
    unawaited(_reportOnce());
    _timer = Timer.periodic(AppConfig.locationInterval, (_) => _reportOnce());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _reportOnce() async {
    // Skip rather than queue: a backlog of stale positions is worse than a
    // gap, because it would replay a journey the rider already finished.
    if (_sending) return;
    _sending = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: AppConfig.locationDistanceFilterMetres,
        ),
      ).timeout(const Duration(seconds: 15));

      await ApiService.instance.sendLocation(
        position.latitude,
        position.longitude,
        accuracyMetres: position.accuracy,
        speedKph: position.speed * 3.6,
      );
    } catch (e) {
      // Losing a fix or a request is normal on the road. The next tick
      // tries again; the dashboard labels the gap.
      dev.log('location report skipped: $e', name: 'LocationService');
    } finally {
      _sending = false;
    }
  }
}
