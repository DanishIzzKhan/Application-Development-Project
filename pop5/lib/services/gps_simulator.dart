import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'owner_api.dart';

enum SimRoute { inside, warning, outside }

/// Sends simulated GPS routes through the server's `simulate_rental_location` RPC.
/// Works from Chrome or phone for testing ADP-14, ADP-62, ADP-64, ADP-66, ADP-68 & ADP-69.
class GpsSimulator {
  static const Distance _geo = Distance();
  Timer? _timer;
  int _index = 0;
  int _runId = 0;
  bool _inFlight = false;

  bool get isRunning => _timer != null;

  static List<LatLng> buildRoute({
    required SimRoute route,
    required LatLng center,
    required double radiusMeters,
  }) {
    final safeWarn = math.max(0.0, radiusMeters - 45.0);
    return switch (route) {
      SimRoute.inside => [
          _geo.offset(center, radiusMeters * 0.15, 90),
          _geo.offset(center, radiusMeters * 0.30, 80),
          _geo.offset(center, radiusMeters * 0.45, 70),
          _geo.offset(center, radiusMeters * 0.35, 45),
        ],
      // Enters the 100 m boundary warning band without leaving.
      SimRoute.warning => [
          _geo.offset(center, radiusMeters * 0.60, 90),
          _geo.offset(center, math.max(0.0, radiusMeters - 120.0), 90),
          _geo.offset(center, safeWarn, 90),
        ],
      // Crosses inside -> warning -> outside (triggers ADP-66 & ADP-68).
      SimRoute.outside => [
          _geo.offset(center, math.max(0.0, radiusMeters - 120.0), 90),
          _geo.offset(center, safeWarn, 90),
          _geo.offset(center, radiusMeters + 90.0, 90),
          _geo.offset(center, radiusMeters + 200.0, 90),
        ],
    };
  }

  void start({
    required String rentalId,
    required SimRoute route,
    required LatLng center,
    required double radiusMeters,
    Duration interval = const Duration(seconds: 3),
    void Function(LatLng point, String? status)? onStep,
    void Function()? onDone,
    void Function(Object error)? onError,
  }) {
    stop();
    final currentRun = _runId;
    final points = buildRoute(
      route: route,
      center: center,
      radiusMeters: radiusMeters,
    );

    Future<void> pushNext() async {
      if (_inFlight || currentRun != _runId) return;
      if (_index >= points.length) {
        stop();
        onDone?.call();
        return;
      }
      _inFlight = true;
      final p = points[_index++];
      try {
        final res = await OwnerApi.simulateRentalPoint(
          rentalId: rentalId,
          lat: p.latitude,
          lng: p.longitude,
        );
        if (currentRun != _runId) return;
        onStep?.call(p, res['status']?.toString());
        if (currentRun != _runId) return;
        if (_index >= points.length) {
          stop();
          onDone?.call();
        }
      } catch (e) {
        if (currentRun != _runId) return;
        stop();
        onError?.call(e);
      } finally {
        if (currentRun == _runId) {
          _inFlight = false;
        }
      }
    }

    _timer = Timer.periodic(interval, (_) => pushNext());
    pushNext();
  }

  void stop() {
    _runId++;
    _timer?.cancel();
    _timer = null;
    _index = 0;
    _inFlight = false;
  }
}
