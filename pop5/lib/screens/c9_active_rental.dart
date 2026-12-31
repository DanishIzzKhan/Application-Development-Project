import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/active_rental.dart';
import '../services/api.dart';
import '../services/location_reporter.dart';
import '../theme.dart';
import '../widgets/app_nav.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c3_vehicles.dart';
import 'c8_receipt.dart';
import 'c10_extend_rental.dart';
import 'c11_report_problem.dart';
import 'c12_my_rentals.dart';
import 'c13_notifications.dart';
import 'c14_settings.dart';

/// C9 Active rental. One screen with three looks that switch by themselves
/// as the clock runs:
///   more than 10 min left -> C9, 10 min or less -> C9b, past the end -> C9c.
///
/// It also checks the booking every few seconds, so it follows the owner:
///   owner taps "Returned" -> the timer stops, "the shop is checking it"
///   owner ends the rental -> "Your rental has ended" and the receipt opens.
class ActiveRentalScreen extends StatefulWidget {
  final String bookingId; // rentals.id
  const ActiveRentalScreen({super.key, required this.bookingId});

  @override
  State<ActiveRentalScreen> createState() => _ActiveRentalScreenState();
}

class _ActiveRentalScreenState extends State<ActiveRentalScreen> {
  static const LatLng _defaultParkCenter = LatLng(1.5605, 103.6385);
  static const double _defaultGeofenceRadiusMeters = 800.0;
  static const Distance _geoDistance = Distance();

  final MapController _mapController = MapController();
  RealtimeChannel? _vehicleChannel;

  /// From the GPS check: 'inside' | 'near' | 'outside' | 'denied' | 'stopped'.
  String _geo = 'pending';
  DateTime? _gpsStatusAt;
  bool _gpsListening = false;

  // Geofence & live vehicle telemetry
  LatLng _parkCenter = _defaultParkCenter;
  double _geofenceRadiusMeters = _defaultGeofenceRadiusMeters;
  String? _vehicleId;
  double? _vehicleLat;
  double? _vehicleLng;
  DateTime? _locationUpdatedAt;
  double _distanceKm = 0.0;
  List<_TrailPoint> _trail = const [];
  bool _loadingTrail = false;
  String? _lastTrailKey;

  bool _mapReady = false;
  bool _hasCenteredOnce = false;
  bool _settingsLoaded = false;

  ActiveRental? _r;
  String? _error;
  bool _loading = true;
  int _unread = 0;
  DateTime _now = DateTime.now();
  Timer? _ticker;
  Timer? _poll; // checks the booking for the owner's Returned / End

  @override
  void initState() {
    super.initState();
    _loadGeofenceSettings();
    _load();
    _subscribeRealtimeVehicle();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _poll =
        Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poll?.cancel();
    // the shared reporter keeps running after this screen closes
    LocationReporter.status.removeListener(_onGpsStatus);
    if (_vehicleChannel != null) {
      supabase.removeChannel(_vehicleChannel!);
      _vehicleChannel = null;
    }
    _mapController.dispose();
    super.dispose();
  }

  bool get _hasFreshFix {
    final seen = _locationUpdatedAt;
    if (_vehicleLat == null || _vehicleLng == null || seen == null) {
      return false;
    }
    return _now.difference(seen).abs() < const Duration(minutes: 2) ||
        seen.isAfter(_now);
  }

  double? get _distanceFromCenterMeters {
    if (!_hasFreshFix) return null;
    return _geoDistance.as(
      LengthUnit.Meter,
      _parkCenter,
      LatLng(_vehicleLat!, _vehicleLng!),
    );
  }

  String? get _dbGeofenceState {
    final dist = _distanceFromCenterMeters;
    if (dist == null) return null;
    if (dist > _geofenceRadiusMeters) return 'outside';
    final warnStart = math.max(0.0, _geofenceRadiusMeters - 100.0);
    if (dist > warnStart) return 'near';
    return 'inside';
  }

  /// Combines live DB position with the phone's `LocationReporter` status so
  /// banners stay accurate in real time.
  String get _effectiveGeo {
    // these two always win: the shop cannot see the vehicle properly
    if (_geo == 'mocked' || _geo == 'denied') return _geo;
    final dbState = _dbGeofenceState;
    if (dbState != null) {
      final localIsFresh =
          _geo == 'inside' || _geo == 'near' || _geo == 'outside';
      final localNewer = _gpsStatusAt != null &&
          _locationUpdatedAt != null &&
          _gpsStatusAt!.difference(_locationUpdatedAt!) >
              const Duration(seconds: 2);
      if (localIsFresh && localNewer) return _geo;
      return dbState;
    }
    return _geo;
  }

  double _defaultZoomForRadius(double radiusMeters) {
    if (radiusMeters >= 1200) return 13.6;
    if (radiusMeters >= 750) return 14.2;
    return 14.8;
  }

  void _subscribeRealtimeVehicle() {
    try {
      _vehicleChannel = supabase
          .channel('c9-vehicle-gps-${widget.bookingId}')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'vehicles',
            callback: (payload) {
              if (!mounted) return;
              final updatedId = payload.newRecord['id']?.toString();
              if (_vehicleId == null || updatedId == _vehicleId) {
                _load(silent: true);
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('C9 realtime vehicle subscription skipped: $e');
    }
  }

  Future<void> _loadGeofenceSettings() async {
    try {
      final s = await supabase
          .from('shop_settings')
          .select('geofence_lat, geofence_lng, geofence_radius_meters')
          .eq('id', 1)
          .maybeSingle();
      if (!mounted) return;
      final lat = (s?['geofence_lat'] as num?)?.toDouble();
      final lng = (s?['geofence_lng'] as num?)?.toDouble();
      final radius = (s?['geofence_radius_meters'] as num?)?.toDouble();
      setState(() {
        if (lat != null && lng != null) {
          _parkCenter = LatLng(lat, lng);
        }
        if (radius != null && radius > 0) {
          _geofenceRadiusMeters = radius;
        }
        _settingsLoaded = true;
      });
    } catch (e) {
      debugPrint('C9 geofence settings fallback: $e');
      _settingsLoaded = true;
    }
  }

  /// [silent] = the 5-second check: no spinner, errors ignored.
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
      if (!_settingsLoaded) {
        await _loadGeofenceSettings();
      }
    }
    try {
      final row = await supabase
          .from('rentals')
          .select(
              '*, vehicles(id, type, display_name, lat, lng, location_updated_at)')
          .eq('id', widget.bookingId)
          .single();
      if (!mounted) return;
      if (row['status'] == 'completed') {
        _rentalEnded();
        return;
      }

      final vMap = row['vehicles'] as Map?;
      final vId = (row['vehicle_id'] ?? vMap?['id'])?.toString();
      final vLat = double.tryParse(vMap?['lat']?.toString() ?? '');
      final vLng = double.tryParse(vMap?['lng']?.toString() ?? '');
      final seen =
          DateTime.tryParse(vMap?['location_updated_at']?.toString() ?? '')
              ?.toLocal();
      final distKm = (row['distance_km'] as num?)?.toDouble() ?? _distanceKm;

      final unread = silent ? _unread : await Api.fetchUnreadCount();
      if (!mounted) return;

      final parsed = ActiveRental.fromMap(row);
      setState(() {
        _r = parsed;
        _unread = unread;
        _vehicleId = vId;
        _vehicleLat = vLat;
        _vehicleLng = vLng;
        _locationUpdatedAt = seen;
        _distanceKm = distKm;
      });

      if (parsed.actualEnd != null) {
        LocationReporter.stopAll();
      } else {
        _startGps();
      }

      final trailKey = '${seen?.toIso8601String() ?? 'none'}-$silent';
      if (!silent || _lastTrailKey != seen?.toIso8601String()) {
        _loadTrailIfNeeded(key: seen?.toIso8601String() ?? trailKey);
      }

      if (_mapReady && !_hasCenteredOnce) {
        _recenterMap();
      }
    } catch (e) {
      if (!silent && mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  /// Attempts to load breadcrumb points for this rental. Silently skipped if
  /// RLS limits `rental_locations` reads to owners.
  Future<void> _loadTrailIfNeeded({required String key}) async {
    if (_loadingTrail) return;
    _loadingTrail = true;
    try {
      final rows = await supabase
          .from('rental_locations')
          .select('lat, lng, geofence_state')
          .eq('rental_id', widget.bookingId)
          .order('recorded_at', ascending: true)
          .limit(200);
      if (!mounted) return;
      final points = <_TrailPoint>[];
      for (final raw in rows) {
        final lat = (raw['lat'] as num?)?.toDouble();
        final lng = (raw['lng'] as num?)?.toDouble();
        if (lat == null || lng == null) continue;
        points.add(_TrailPoint(
          point: LatLng(lat, lng),
          state: (raw['geofence_state'] ?? 'inside').toString(),
        ));
      }
      setState(() {
        _trail = points;
        _lastTrailKey = key;
      });
    } catch (e) {
      debugPrint('C9 trail load skipped: $e');
    } finally {
      _loadingTrail = false;
    }
  }

  /// Makes sure the shared reporter is running and follows its status.
  void _startGps() {
    final r = _r;
    if (r == null || r.actualEnd != null) return;
    LocationReporter.ensureRunning(widget.bookingId);
    if (!_gpsListening) {
      _gpsListening = true;
      LocationReporter.status.addListener(_onGpsStatus);
    }
    _onGpsStatus();
  }

  void _onGpsStatus() {
    if (!mounted) return;
    final s = LocationReporter.status.value;
    if (s == _geo) return;
    setState(() {
      _geo = s;
      _gpsStatusAt = DateTime.now();
    });
  }

  void _retryGps() {
    LocationReporter.stopAll();
    setState(() {
      _geo = 'pending';
      _gpsStatusAt = DateTime.now();
    });
    _startGps();
  }

  void _recenterMap() {
    if (!_mapReady || !mounted) return;
    _hasCenteredOnce = true;
    if (_hasFreshFix) {
      final userPos = LatLng(_vehicleLat!, _vehicleLng!);
      final bounds = CameraFit.coordinates(
        coordinates: [_parkCenter, userPos],
        padding: const EdgeInsets.all(34),
        maxZoom: 16.0,
      );
      _mapController.fitCamera(bounds);
      return;
    }
    _mapController.move(
      _parkCenter,
      _defaultZoomForRadius(_geofenceRadiusMeters),
    );
  }

  /// The owner ended the rental: stop checking and show the receipt.
  void _rentalEnded() {
    LocationReporter.stopAll();
    LocationReporter.status.removeListener(_onGpsStatus);
    _gpsListening = false;
    _poll?.cancel();
    _ticker?.cancel();
    if (_vehicleChannel != null) {
      supabase.removeChannel(_vehicleChannel!);
      _vehicleChannel = null;
    }
    showToast(context, 'Your rental has ended.');
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ReceiptScreen(bookingId: widget.bookingId)));
  }

  Future<void> _extend() async {
    final r = _r;
    if (r == null) return;
    final ok = await showExtendSheet(context, r);
    if (ok == true && mounted) {
      showToast(context, 'Rental extended.');
      _load();
    }
  }

  void _report() {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReportProblemScreen(bookingId: widget.bookingId)));
  }

  void _openTab(int index) {
    final Widget dest = switch (index) {
      0 => const VehiclesScreen(),
      1 => const MyRentalsScreen(),
      2 => const NotificationsScreen(),
      _ => const SettingsScreen(),
    };
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => dest,
        transitionDuration: Duration.zero,
      ),
      (_) => false,
    );
  }

  String _hms(Duration d) {
    final s = d.inSeconds.abs();
    final h = s ~/ 3600;
    final m = ((s % 3600) ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$h:$m:$sec';
  }

  int _stateRank(String state) {
    switch (state) {
      case 'outside':
        return 2;
      case 'near':
        return 1;
      default:
        return 0;
    }
  }

  String _worseState(String a, String b) {
    return _stateRank(a) >= _stateRank(b) ? a : b;
  }

  Color _geoColor(String state) {
    switch (state) {
      case 'outside':
        return AppColors.red;
      case 'near':
        return AppColors.orange;
      case 'denied':
        return AppColors.amber;
      case 'inside':
        return AppColors.green;
      default:
        return AppColors.teal;
    }
  }

  List<Polyline> _buildTrailPolylines() {
    if (_trail.length < 2) return const [];
    final segments = <Polyline>[];
    for (int i = 1; i < _trail.length; i++) {
      final prev = _trail[i - 1];
      final curr = _trail[i];
      final state = _worseState(prev.state, curr.state);
      segments.add(
        Polyline(
          points: [prev.point, curr.point],
          strokeWidth: 4.0,
          color: _geoColor(state),
        ),
      );
    }
    return segments;
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppHeader(title: r?.vehicleName ?? 'Rental', showBack: false),
      bottomNavigationBar: SafeArea(
        child: CustomerNavBar(
            currentIndex: 1, unread: _unread, onSelect: _openTab),
      ),
      body: SafeArea(
        child: _loading && r == null
            ? const BikeLoading()
            : r == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('Could not load this rental.\n$_error',
                              textAlign: TextAlign.center,
                              style: inter(14, color: AppColors.text2)),
                        ),
                        TextButton(
                            onPressed: _load, child: const Text('Try again')),
                      ],
                    ),
                  )
                : _content(r),
      ),
    );
  }

  Widget _content(ActiveRental r) {
    // Once the owner taps "Returned", the clock stops at the return time.
    final returned = r.actualEnd != null;
    final at = r.actualEnd ?? _now;
    final left = r.timeLeft(at);
    final overdue = left.isNegative;
    final tenMin = !returned && !overdue && left <= const Duration(minutes: 10);
    final lateBy = r.lateBy(at);
    final fraction = overdue
        ? 0.0
        : (left.inSeconds / r.bookedDuration.inSeconds).clamp(0.0, 1.0);
    final blocks = r.lateBlocks(at);
    final minsLeft = (left.inSeconds / 60).ceil();

    final effectiveGeo = _effectiveGeo;
    final nearBoundary = effectiveGeo == 'near';
    final outsideBoundary = effectiveGeo == 'outside';
    final locationOff = effectiveGeo == 'denied';
    final mockedLocation = effectiveGeo == 'mocked';
    final insideBoundary = effectiveGeo == 'inside';
    final hasFreshFix = _hasFreshFix;
    final distMeters = _distanceFromCenterMeters;

    final showBanner = returned ||
        overdue ||
        tenMin ||
        nearBoundary ||
        outsideBoundary ||
        locationOff ||
        mockedLocation ||
        insideBoundary;

    return FormScroll(
      children: [
        // ---- banner ----
        if (returned)
          _banner(
              Icons.check_circle_outline,
              'Vehicle returned at ${clockLabel(r.actualEnd!)}.',
              ' The shop is checking it and will end your rental.',
              AppColors.green,
              AppColors.greenSoft)
        else if (overdue)
          _banner(
              Icons.warning_amber_rounded,
              'Overdue.',
              ' Please return the vehicle to the shop now.',
              AppColors.red,
              AppColors.redSoft)
        else if (tenMin)
          _banner(
              Icons.timer_outlined,
              '$minsLeft minute${minsLeft == 1 ? '' : 's'} left.',
              ' Head back to the shop or extend now.',
              AppColors.amber,
              AppColors.amberSoft)
        else if (outsideBoundary)
          _banner(
              Icons.location_off_outlined,
              'You are outside the allowed area.',
              ' Please bring the vehicle back now.',
              AppColors.red,
              AppColors.redSoft)
        else if (nearBoundary)
          _banner(Icons.location_on_outlined, 'Near the park boundary.',
              ' Please turn back.', AppColors.orange, AppColors.orangeSoft)
        else if (locationOff)
          _banner(
              Icons.location_disabled_outlined,
              'Location is off.',
              ' Turn it on so the shop can see where the vehicle is.',
              AppColors.amber,
              AppColors.amberSoft)
        else if (mockedLocation)
          _banner(
              Icons.gpp_bad_outlined,
              'Fake location detected.',
              ' Turn off mock locations so the shop can track the vehicle.',
              AppColors.red,
              AppColors.redSoft)
        else if (insideBoundary)
          _banner(
              Icons.location_on_outlined,
              'You are inside the park area.',
              ' Location is shared with the shop.',
              AppColors.green,
              AppColors.greenSoft),
        if (showBanner) const SizedBox(height: 14),

        // ---- countdown ring (in a white card) ----
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: AppColors.softShadow,
          ),
          child: Column(
            children: [
              Center(
                child: SizedBox(
                  width: 190,
                  height: 190,
                  child: CustomPaint(
                    painter: _RingPainter(
                        fraction: fraction,
                        dashed: overdue,
                        color: overdue
                            ? AppColors.red
                            : tenMin
                                ? AppColors.amber
                                : AppColors.teal),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                            overdue
                                ? Icons.warning_amber_rounded
                                : Icons.timer_outlined,
                            size: 26,
                            color: overdue
                                ? AppColors.red
                                : tenMin
                                    ? AppColors.amber
                                    : AppColors.teal),
                        const SizedBox(height: 6),
                        Text(overdue ? '+${_hms(lateBy)}' : _hms(left),
                            style: inter(overdue ? 26 : 32,
                                weight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(overdue ? 'overdue' : 'remaining',
                            style: inter(13, color: AppColors.text2)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (!overdue)
                Text('Return by ${clockLabel(r.end)}',
                    textAlign: TextAlign.center,
                    style: inter(13, weight: FontWeight.w600)),
            ],
          ),
        ),

        // ---- extra charge card (overdue only) ----
        if (overdue) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(returned ? 'Late charge' : 'Late charge so far',
                        style: inter(14, weight: FontWeight.w600)),
                    Text(
                        blocks == 0
                            ? 'None yet'
                            : '$blocks × ${rmOrX(r.lateRate)}',
                        style: inter(14, weight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  returned
                      ? (blocks == 0
                          ? 'Returned within the ${r.graceMinutes} min free period. Nothing to pay.'
                          : 'The owner will add ${rmOrX(r.lateCharge(at))} to your account when the vehicle is checked. Pay it in the app or at the counter.')
                      : blocks == 0
                          ? 'You are inside the ${r.graceMinutes} min free period. Charges start after ${clockLabel(r.nextChargeAt(_now))}.'
                          : 'Late time adds ${rmOrX(r.lateRate)} every 20 minutes. Return by ${clockLabel(r.nextChargeAt(_now))} to avoid the next charge. You pay it in the app or at the counter after the owner checks the vehicle.',
                  style: inter(12, color: AppColors.text2),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),

        // ---- live OpenStreetMap + geofence boundary ----
        _liveMapBox(
          height: overdue ? 180 : 210,
          effectiveGeo: effectiveGeo,
          hasFreshFix: hasFreshFix,
          distMeters: distMeters,
          returned: returned,
        ),
        const SizedBox(height: 10),
        _locationStatusRow(
          effectiveGeo: effectiveGeo,
          hasFreshFix: hasFreshFix,
          distMeters: distMeters,
          returned: returned,
        ),

        const Spacer(),
        const SizedBox(height: 14),

        // ---- actions (none when overdue or returned: no more extending) ----
        if (!overdue && !returned)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: tenMin
                      ? FilledButton(
                          onPressed: _extend,
                          style: _filledStyle,
                          child: Text('Extend 20 min',
                              style: inter(15,
                                  weight: FontWeight.w600,
                                  color: Colors.white)),
                        )
                      : OutlinedButton(
                          onPressed: _extend,
                          style: _outlinedStyle,
                          child: Text('Extend 20 min',
                              style: inter(15, weight: FontWeight.w600)),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _report,
                    style: _outlinedStyle,
                    child: Text('Report a problem',
                        style: inter(15, weight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          )
        else
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: _report,
              style: _outlinedStyle,
              child: Text('Report a problem',
                  style: inter(15, weight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }

  Widget _locationStatusRow({
    required String effectiveGeo,
    required bool hasFreshFix,
    required double? distMeters,
    required bool returned,
  }) {
    final locationOff = effectiveGeo == 'denied' && !hasFreshFix;
    final statusIcon = returned
        ? Icons.check_circle_outline
        : (locationOff
            ? Icons.location_disabled_outlined
            : Icons.location_on_outlined);
    final iconColor = returned
        ? AppColors.green
        : (hasFreshFix ? _geoColor(effectiveGeo) : AppColors.text2);

    final parts = <String>[];
    if (returned) {
      parts.add('Tracking stopped');
    } else if (locationOff) {
      parts.add('Location sharing off');
    } else if (!hasFreshFix && effectiveGeo == 'pending') {
      parts.add('Finding GPS location…');
    } else if (!hasFreshFix && effectiveGeo == 'stopped') {
      parts.add('Location sharing paused');
    } else {
      parts.add('Location sharing on');
    }
    if (distMeters != null) {
      parts.add('${distMeters.round()} m from center');
    }
    if (_distanceKm > 0) {
      parts.add('${_distanceKm.toStringAsFixed(2)} km ridden');
    }

    return Row(
      children: [
        Icon(statusIcon, size: 16, color: iconColor),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            parts.join(' · '),
            style: inter(12.5, color: AppColors.dark),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!returned && locationOff)
          TextButton(
            onPressed: _retryGps,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              'Retry',
              style:
                  inter(12.5, weight: FontWeight.w700, color: AppColors.teal),
            ),
          ),
      ],
    );
  }

  Widget _liveMapBox({
    required double height,
    required String effectiveGeo,
    required bool hasFreshFix,
    required double? distMeters,
    required bool returned,
  }) {
    final radius = _geofenceRadiusMeters;
    final markerColor = _geoColor(effectiveGeo);
    final userPos = hasFreshFix ? LatLng(_vehicleLat!, _vehicleLng!) : null;
    final markerText = switch (effectiveGeo) {
      'outside' => 'You · OUT',
      'near' => 'You · NEAR',
      _ => 'You',
    };

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider, width: 1.2),
        boxShadow: AppColors.softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: userPos ?? _parkCenter,
              initialZoom: _defaultZoomForRadius(radius),
              minZoom: 12.0,
              maxZoom: 18.5,
              onMapReady: () {
                _mapReady = true;
                _recenterMap();
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.isygear.rentals',
              ),
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: _parkCenter,
                    radius: radius,
                    useRadiusInMeter: true,
                    color: AppColors.teal.withValues(alpha: 0.08),
                    borderColor: AppColors.teal,
                    borderStrokeWidth: 2.0,
                  ),
                  if (radius > 100)
                    CircleMarker(
                      point: _parkCenter,
                      radius: radius - 100,
                      useRadiusInMeter: true,
                      color: Colors.transparent,
                      borderColor: AppColors.orange.withValues(alpha: 0.75),
                      borderStrokeWidth: 1.5,
                    ),
                ],
              ),
              if (_trail.length >= 2)
                PolylineLayer(polylines: _buildTrailPolylines()),
              MarkerLayer(
                markers: [
                  // Shop / park hub marker
                  Marker(
                    point: _parkCenter,
                    width: 30,
                    height: 30,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.ink,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  // Real live "You" marker only when a fresh fix is available
                  if (userPos != null)
                    Marker(
                      point: userPos,
                      width: 102,
                      height: 34,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: markerColor,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.my_location,
                                size: 12,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                markerText,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SimpleAttributionWidget(
                source: Text('OpenStreetMap'),
              ),
            ],
          ),

          // Top-left allowed area pill
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.divider),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.gps_fixed,
                    size: 12,
                    color: AppColors.ink,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Allowed area · ${radius.round()}m',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Top-right re-center button
          Positioned(
            right: 10,
            top: 10,
            child: Material(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _recenterMap,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: const Icon(
                    Icons.my_location,
                    size: 16,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
          ),

          // Bottom-left waiting pill when no recent GPS fix is present
          if (!returned && !hasFreshFix)
            Positioned(
              left: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Text(
                  effectiveGeo == 'denied'
                      ? 'Turn on GPS to see your pin'
                      : 'Waiting for GPS signal…',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  ButtonStyle get _outlinedStyle => OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.teal, width: 1.5),
        foregroundColor: AppColors.teal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );

  ButtonStyle get _filledStyle => FilledButton.styleFrom(
        backgroundColor: AppColors.teal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );

  Widget _banner(
      IconData icon, String bold, String rest, Color tint, Color soft) {
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: tint),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: inter(13.5, color: AppColors.ink),
                  children: [
                    TextSpan(
                        text: bold,
                        style: inter(13.5, weight: FontWeight.w800)),
                    TextSpan(text: rest),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrailPoint {
  final LatLng point;
  final String state;

  const _TrailPoint({
    required this.point,
    required this.state,
  });
}

/// Track + arc (remaining time), or a dashed ring when overdue.
class _RingPainter extends CustomPainter {
  final double fraction;
  final bool dashed;
  final Color color;
  _RingPainter(
      {required this.fraction, required this.dashed, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - stroke / 2,
    );
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.divider;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = dashed ? StrokeCap.butt : StrokeCap.round
      ..color = color;

    canvas.drawArc(rect, 0, 2 * math.pi, false, track);
    if (dashed) {
      const dashes = 28;
      const step = 2 * math.pi / dashes;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(rect, -math.pi / 2 + i * step, step * 0.55, false, arc);
      }
    } else if (fraction > 0) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, arc);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.fraction != fraction || old.dashed != dashed || old.color != color;
}
