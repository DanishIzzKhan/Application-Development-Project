import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';

/// Sends the phone's position to the server while a rental is active.
///
/// status values given to [onStatus]:
///   'inside' | 'near' | 'outside'  -> from the server's geofence check
///   'denied'                       -> location permission / service is off
///   'stopped'                      -> the rental is no longer active
/// Works while the app is open (foreground).
class LocationReporter {
  final String rentalId;
  final void Function(String status) onStatus;
  Timer? _timer;
  bool _busy = false;
  bool _stopped = false;

  LocationReporter({required this.rentalId, required this.onStatus});

  Future<void> start() async {
    await _tick();
    if (_stopped) return;
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _tick());
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
  }

  Future<bool> _allowed() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  Future<void> _tick() async {
    if (_busy || _stopped) return;
    _busy = true;
    try {
      if (!await _allowed()) {
        onStatus('denied');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final res = await supabase.rpc('report_my_location', params: {
        'p_rental_id': rentalId,
        'p_lat': pos.latitude,
        'p_lng': pos.longitude,
      });
      final status = (res is Map ? res['status'] : null)?.toString();
      if (status != null && !_stopped) onStatus(status);
      if (status == 'stopped') stop();
    } catch (e) {
      debugPrint('Location report skipped: $e');
    } finally {
      _busy = false;
    }
  }
}
