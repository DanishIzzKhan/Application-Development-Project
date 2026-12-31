import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';

/// Sends the phone's position to the shop while a rental is active.
///
/// One shared reporter runs for the whole app (not for one screen), so
/// tracking keeps going when the customer leaves the rental screen to look
/// at vehicles, notifications and so on. Screens listen to [status]:
///   'inside' | 'near' | 'outside'  -> from the server's geofence check
///   'denied'                       -> location permission / service is off
///   'mocked'                       -> the phone reports a fake location
///   'weak'                         -> GPS too inaccurate right now (ignored)
///   'stopped'                      -> the rental is no longer active
/// Works while the app is open (foreground).
class LocationReporter {
  /// How often the phone reports its position.
  static const Duration every = Duration(seconds: 5);

  static LocationReporter? _current;

  /// Latest status of the shared reporter.
  static final ValueNotifier<String> status = ValueNotifier<String>('pending');

  /// Starts reporting for [rentalId] unless it is already running.
  static void ensureRunning(String rentalId) {
    final c = _current;
    if (c != null && c.rentalId == rentalId && !c._stopped) return;
    c?.stop();
    status.value = 'pending';
    _current = LocationReporter._(rentalId)..start();
  }

  /// Stops reporting (rental ended or finished).
  static void stopAll() {
    _current?.stop();
    _current = null;
    status.value = 'pending';
  }

  final String rentalId;
  Timer? _timer;
  bool _busy = false;
  bool _stopped = false;

  LocationReporter._(this.rentalId);

  Future<void> start() async {
    await _tick();
    if (_stopped) return;
    _timer = Timer.periodic(every, (_) => _tick());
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

  void _set(String s) {
    if (!_stopped && identical(_current, this)) status.value = s;
  }

  Future<void> _tick() async {
    if (_busy || _stopped) return;
    // signed out: nothing to report
    if (supabase.auth.currentUser == null) {
      stop();
      return;
    }
    _busy = true;
    try {
      if (!await _allowed()) {
        _set('denied');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final res = await supabase.rpc('report_my_location', params: {
        'p_rental_id': rentalId,
        'p_lat': pos.latitude,
        'p_lng': pos.longitude,
        'p_accuracy': pos.accuracy,
        'p_mocked': pos.isMocked,
      });
      final s = (res is Map ? res['status'] : null)?.toString();
      if (s != null) _set(s);
      if (s == 'stopped') stop();
    } catch (e) {
      debugPrint('Location report skipped: $e');
    } finally {
      _busy = false;
    }
  }
}
