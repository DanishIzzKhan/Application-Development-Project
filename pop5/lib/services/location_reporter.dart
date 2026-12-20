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
  static const Duration _interval = Duration(seconds: 15);
  static const Duration _fixTimeout = Duration(seconds: 12);

  final String rentalId;
  final void Function(String status) onStatus;

  Timer? _timer;
  int _runId = 0;
  bool _busy = false;
  bool _stopped = false;
  bool _permissionRequested = false;

  LocationReporter({required this.rentalId, required this.onStatus});

  Future<void> start() async {
    final run = ++_runId;
    _stopped = false;
    _permissionRequested = false;
    _timer?.cancel();
    _timer = null;

    await _tick(run);
    if (_stopped || run != _runId) {
      return;
    }
    _timer = Timer.periodic(_interval, (_) => _tick(run));
  }

  void stop() {
    _runId++;
    _stopped = true;
    _timer?.cancel();
    _timer = null;
  }

  Future<bool> _allowed() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && !_permissionRequested) {
      _permissionRequested = true;
      permission = await Geolocator.requestPermission();
    }

    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  Future<void> _tick(int run) async {
    if (_busy || _stopped || run != _runId) {
      return;
    }
    _busy = true;
    try {
      final allowed = await _allowed();
      if (_stopped || run != _runId) {
        return;
      }
      if (!allowed) {
        onStatus('denied');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: _fixTimeout,
        ),
      );
      if (_stopped || run != _runId) {
        return;
      }

      final res = await supabase.rpc('report_my_location', params: {
        'p_rental_id': rentalId,
        'p_lat': pos.latitude,
        'p_lng': pos.longitude,
      });
      if (_stopped || run != _runId) {
        return;
      }

      final status = (res is Map ? res['status'] : null)?.toString();
      if (status != null && status.isNotEmpty) {
        onStatus(status);
      }
      if (status == 'stopped') {
        stop();
      }
    } on PermissionDeniedException catch (e) {
      debugPrint('Location permission denied: $e');
      if (!_stopped && run == _runId) {
        onStatus('denied');
      }
    } on LocationServiceDisabledException catch (e) {
      debugPrint('Location service disabled: $e');
      if (!_stopped && run == _runId) {
        onStatus('denied');
      }
    } on TimeoutException catch (e) {
      debugPrint('Location fix timed out: $e');
    } catch (e) {
      debugPrint('Location report skipped: $e');
    } finally {
      _busy = false;
    }
  }
}
