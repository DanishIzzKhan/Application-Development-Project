import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/o7b_route_history.dart';
import '../services/api.dart';
import '../services/gps_simulator.dart';
import '../services/owner_api.dart';
import '../theme.dart';
import '../widgets/bike_loader.dart';
import '../widgets/friendly_error.dart';

class O7LiveMapScreen extends StatefulWidget {
  const O7LiveMapScreen({super.key});

  @override
  State<O7LiveMapScreen> createState() => _O7LiveMapScreenState();
}

class _O7LiveMapScreenState extends State<O7LiveMapScreen> {
  static const Color _dark = AppColors.ink;
  static const Color _muted = AppColors.text2;
  static const Color _border = AppColors.divider;

  static const Color _insideColor = Color(0xFF16A34A);
  static const Color _nearColor = Color(0xFFD97706);
  static const Color _outsideColor = Color(0xFFDC2626);
  static const Color _noSignalColor = Color(0xFF6B7280);

  final MapController _mapController = MapController();
  final GpsSimulator _simulator = GpsSimulator();
  RealtimeChannel? _vehicleChannel;

  OwnerLiveMapData? _data;
  bool _loading = true;
  bool _refreshing = false;
  bool _updating = false;
  bool _mapReady = false;
  String? _error;

  // Active GPS simulation state
  String? _simulatingRentalId;
  String? _simulatingCode;
  SimRoute? _simulatingRoute;
  String? _simStatusText;
  int _simStepCount = 0;

  // Top unified feedback banner state (green = success, red = error)
  String? _bannerTitle;
  String? _bannerMessage;
  bool _bannerIsError = false;

  @override
  void initState() {
    super.initState();
    _loadMap();
    _subscribeRealtimeGps();
  }

  @override
  void dispose() {
    _simulator.stop();
    if (_vehicleChannel != null) {
      supabase.removeChannel(_vehicleChannel!);
    }
    _mapController.dispose();
    super.dispose();
  }

  void _showTopBanner({
    required String title,
    required String message,
    bool isError = false,
  }) {
    setState(() {
      _bannerTitle = title;
      _bannerMessage = message;
      _bannerIsError = isError;
    });
  }

  void _subscribeRealtimeGps() {
    try {
      _vehicleChannel = supabase
          .channel('o7-live-vehicles-gps')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'vehicles',
            callback: (_) {
              if (mounted) _loadMap(silent: true);
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Realtime GPS subscription skipped: $e');
    }
  }

  Future<void> _loadMap({bool silent = false}) async {
    final hasData = _data != null;
    if (!silent) {
      setState(() {
        if (hasData) {
          _refreshing = true;
        } else {
          _loading = true;
          _mapReady = false;
        }
        _error = null;
      });
    }
    try {
      final result = await OwnerApi.fetchLiveMapData();
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
        _refreshing = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (hasData) {
        setState(() => _refreshing = false);
        if (!silent) {
          _showTopBanner(
            title: 'Failed to refresh live map',
            message: friendlyError(e),
            isError: true,
          );
        }
      } else {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  double _defaultZoomForRadius(double radiusMeters) {
    if (radiusMeters >= 1200) return 13.7;
    if (radiusMeters >= 750) return 14.3;
    return 15.0;
  }

  void _focusOnVehicle(TrackedVehicleMapItem item) {
    if (!_mapReady || !mounted) return;
    _mapController.move(item.position, 15.6);
  }

  void _recenterPark() {
    if (!_mapReady || !mounted) return;
    final center = _data?.parkCenter ?? const LatLng(1.5605, 103.6385);
    final radius = _data?.geofenceRadiusMeters ?? 800.0;
    _mapController.move(center, _defaultZoomForRadius(radius));
  }

  void _openRouteHistory(TrackedVehicleMapItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => O7bRouteHistoryScreen(
          rentalId: item.rentalId,
          vehicleTitle: item.vehicleTitle,
          customerName: item.customerName,
        ),
      ),
    );
  }

  Future<void> _toggleVehicleGeofence(TrackedVehicleMapItem item) async {
    if (_updating) return;
    if (_simulator.isRunning) {
      _stopSimulation();
    }
    setState(() => _updating = true);
    try {
      final radius = _data?.geofenceRadiusMeters ?? 800.0;
      final nextOutside = !item.isOutsideGeofence;
      await OwnerApi.setVehicleGeofenceDemoPosition(
        item: item,
        placeOutside: nextOutside,
        parkCenter: _data?.parkCenter,
        radiusMeters: radius,
      );
      if (!mounted) return;
      _showTopBanner(
        title: nextOutside
            ? 'Geofence breach simulated'
            : 'Vehicle returned to campus',
        message: nextOutside
            ? '${item.shortCode} crossed outside the ${radius.round()}m geofence (alert logged)'
            : '${item.shortCode} returned inside the ${radius.round()}m geofence',
        isError: false,
      );
      await _loadMap(silent: true);
      final updated = _data?.trackedVehicles
          .where((v) => v.vehicleId == item.vehicleId)
          .firstOrNull;
      if (updated != null) {
        _focusOnVehicle(updated);
      }
    } catch (e) {
      if (!mounted) return;
      _showTopBanner(
        title: 'Failed to update GPS position',
        message: friendlyError(e),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _showSimSheet(TrackedVehicleMapItem item) async {
    final radius = (_data?.geofenceRadiusMeters ?? 800.0).round();
    final route = await showModalBottomSheet<SimRoute>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Simulate GPS · ${item.shortCode}',
                style: inter(17, weight: FontWeight.w800, color: _dark),
              ),
              const SizedBox(height: 4),
              Text(
                'Sends breadcrumbs every 3s through the server RPC using the ${radius}m geofence.',
                style: const TextStyle(fontSize: 12.5, color: _muted),
              ),
              const SizedBox(height: 14),
              _simOptionTile(
                context: sheetContext,
                icon: Icons.check_circle_outline,
                color: _insideColor,
                title: 'Inside safe zone',
                subtitle:
                    'Moves smoothly around campus well inside the boundary.',
                route: SimRoute.inside,
              ),
              const SizedBox(height: 8),
              _simOptionTile(
                context: sheetContext,
                icon: Icons.warning_amber_rounded,
                color: _nearColor,
                title: 'Near boundary (warning band)',
                subtitle: 'Enters the inner 100m warning ring without exiting.',
                route: SimRoute.warning,
              ),
              const SizedBox(height: 8),
              _simOptionTile(
                context: sheetContext,
                icon: Icons.gpp_maybe_outlined,
                color: _outsideColor,
                title: 'Cross outside geofence',
                subtitle:
                    'Moves inside -> warning -> outside to trigger alerts.',
                route: SimRoute.outside,
              ),
            ],
          ),
        ),
      ),
    );
    if (route != null && mounted) {
      _startSimulation(item, route);
    }
  }

  Widget _simOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required SimRoute route,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.of(context).pop(route),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: _muted),
          ],
        ),
      ),
    );
  }

  void _startSimulation(TrackedVehicleMapItem item, SimRoute route) {
    final center = _data?.parkCenter ?? const LatLng(1.5605, 103.6385);
    final radius = _data?.geofenceRadiusMeters ?? 800.0;
    final routeName = switch (route) {
      SimRoute.inside => 'inside',
      SimRoute.warning => 'near boundary',
      SimRoute.outside => 'outside',
    };

    setState(() {
      _simulatingRentalId = item.rentalId;
      _simulatingCode = item.shortCode;
      _simulatingRoute = route;
      _simStepCount = 0;
      _simStatusText = 'Starting $routeName route for ${item.shortCode}...';
    });

    _simulator.start(
      rentalId: item.rentalId,
      route: route,
      center: center,
      radiusMeters: radius,
      onStep: (point, status) {
        if (!mounted) return;
        setState(() {
          _simStepCount++;
          final statusSuffix =
              (status != null && status.isNotEmpty) ? ' · state: $status' : '';
          _simStatusText =
              'Simulating ${item.shortCode} ($routeName) · point $_simStepCount$statusSuffix';
        });
        _loadMap(silent: true);
        if (_mapReady) {
          _mapController.move(point, _defaultZoomForRadius(radius) + 0.4);
        }
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          _simulatingRentalId = null;
          _simulatingCode = null;
          _simulatingRoute = null;
          _simStatusText = null;
        });
        _loadMap(silent: true);
        _showTopBanner(
          title: 'GPS simulation complete',
          message:
              '${item.shortCode} finished the $routeName route. Tap Route on ${item.shortCode} to inspect breadcrumbs.',
          isError: false,
        );
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _simulatingRentalId = null;
          _simulatingCode = null;
          _simulatingRoute = null;
          _simStatusText = null;
        });
        _showTopBanner(
          title: 'GPS simulation failed',
          message: friendlyError(error),
          isError: true,
        );
      },
    );
  }

  void _stopSimulation({bool showBanner = false}) {
    final code = _simulatingCode;
    _simulator.stop();
    if (!mounted) return;
    setState(() {
      _simulatingRentalId = null;
      _simulatingCode = null;
      _simulatingRoute = null;
      _simStatusText = null;
    });
    if (showBanner && code != null) {
      _showTopBanner(
        title: 'Simulation stopped',
        message: 'Stopped simulated GPS updates for $code.',
        isError: false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = (_data?.trackedVehicles.length ?? 0) +
        (_data?.noSignalItems.length ?? 0);

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.ink, AppColors.teal],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Live map',
          style: inter(22, weight: FontWeight.w800, color: Colors.white),
        ),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                '$activeCount tracked',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
            tooltip: 'Refresh GPS',
            onPressed: (_loading || _refreshing) ? null : () => _loadMap(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: Colors.transparent),
        ),
      ),
      body: Column(
        children: [
          if (_refreshing)
            const LinearProgressIndicator(minHeight: 2, color: _dark),
          Expanded(
            child: RefreshIndicator(
              color: _dark,
              onRefresh: () => _loadMap(),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 60),
                        child: BikeLoading(),
                      )
                    : (_error != null && _data == null)
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 80),
                            child: Center(
                              child: Column(
                                children: [
                                  Text(
                                    'Failed to load live map:\n$_error',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton(
                                    onPressed: () => _loadMap(),
                                    child: const Text(
                                      'Retry',
                                      style: TextStyle(color: _dark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _buildContent(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBanner() {
    final accentColor =
        _bannerIsError ? const Color(0xFFD93025) : const Color(0xFF1E8E3E);
    final bgColor =
        _bannerIsError ? const Color(0xFFFFF5F5) : const Color(0xFFF3FAF5);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor, width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _bannerIsError ? Icons.error_outline : Icons.check_circle_outline,
            color: accentColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _bannerTitle ?? '',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_bannerMessage != null && _bannerMessage!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '• $_bannerMessage',
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _bannerTitle = null),
            child: Icon(Icons.close, size: 16, color: accentColor),
          ),
        ],
      ),
    );
  }

  Widget _buildSimulationStrip() {
    final color = switch (_simulatingRoute) {
      SimRoute.outside => _outsideColor,
      SimRoute.warning => _nearColor,
      _ => AppColors.teal,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.65), width: 1.1),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _simStatusText ?? 'Simulation running...',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => _stopSimulation(showBanner: true),
            style: TextButton.styleFrom(
              foregroundColor: color,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            child: const Text(
              'Stop',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final data = _data!;
    final tracked = data.trackedVehicles;
    final silentItems = data.noSignalItems;
    final radiusMeters = data.geofenceRadiusMeters;
    final hasAnyRental = tracked.isNotEmpty || silentItems.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_bannerTitle != null) _buildTopBanner(),
        if (_simulatingRentalId != null) _buildSimulationStrip(),

        // Interactive OpenStreetMap + shop_settings Geofence + 100m Warning Ring
        Container(
          height: 320,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: data.parkCenter,
                  initialZoom: _defaultZoomForRadius(radiusMeters),
                  minZoom: 12.0,
                  maxZoom: 18.5,
                  onMapReady: () => _mapReady = true,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.isygear.rentals',
                  ),
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: data.parkCenter,
                        radius: radiusMeters,
                        useRadiusInMeter: true,
                        color: _dark.withValues(alpha: 0.08),
                        borderColor: _dark,
                        borderStrokeWidth: 2.0,
                      ),
                      if (radiusMeters > 100)
                        CircleMarker(
                          point: data.parkCenter,
                          radius: radiusMeters - 100,
                          useRadiusInMeter: true,
                          color: Colors.transparent,
                          borderColor: _nearColor.withValues(alpha: 0.75),
                          borderStrokeWidth: 1.5,
                        ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      // UTM Campus Hub Marker
                      Marker(
                        point: data.parkCenter,
                        width: 116,
                        height: 28,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _border),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.park_outlined, size: 13, color: _dark),
                              SizedBox(width: 3),
                              Text(
                                'UTM Campus',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: _dark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Live Tracked Vehicle Markers
                      ...tracked.map(
                        (item) => Marker(
                          point: item.position,
                          width: 126,
                          height: 40,
                          child: GestureDetector(
                            onTap: () => _focusOnVehicle(item),
                            child: _buildVehicleMarker(item),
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

              // Top-left live GPS status pill
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.gps_fixed, size: 13, color: _dark),
                      const SizedBox(width: 5),
                      Text(
                        'UTM Campus · ${radiusMeters.round()}m geofence',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _dark,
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
                    onTap: _recenterPark,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _border),
                      ),
                      child: const Icon(
                        Icons.my_location,
                        size: 16,
                        color: _dark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Legend pills
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _legendChip('Inside', _insideColor),
            _legendChip('Near (100m ring)', _nearColor),
            _legendChip('Outside', _outsideColor),
            if (silentItems.isNotEmpty)
              _legendChip('No signal', _noSignalColor),
          ],
        ),
        const SizedBox(height: 14),

        // Tracked Vehicles Bounded List
        if (!hasAnyRental)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border, width: 1.2),
            ),
            child: const Text(
              'No tracked rentals are currently active (On rental = 0). Start an app booking in Rentals to track its live GPS location here.',
              style: TextStyle(fontSize: 12.5, color: _muted),
            ),
          )
        else ...[
          if (tracked.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border, width: 1.2),
              ),
              child: const Text(
                'No live GPS updates in the last 2 minutes. Tap Sim on an active rental below to send test coordinates.',
                style: TextStyle(fontSize: 12.5, color: _muted),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border, width: 1.2),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tracked.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: _border),
                itemBuilder: (context, index) {
                  final item = tracked[index];
                  final distText =
                      '${item.distanceMeters.round()}m from center';
                  final statusLabel = switch (item.geofenceState) {
                    'outside' => 'outside geofence',
                    'near' => 'near boundary',
                    _ => 'inside campus',
                  };
                  return InkWell(
                    onTap: () => _focusOnVehicle(item),
                    child: _buildVehicleCardRow(
                      item: item,
                      title: '${item.shortCode} · $statusLabel',
                      subtitle:
                          '${item.timeLeftLabel} · $distText · ${item.customerName}',
                      showQuickToggle: true,
                    ),
                  );
                },
              ),
            ),
          if (silentItems.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'No recent GPS signal (> 2 min)',
              style: inter(14, weight: FontWeight.w700, color: _dark),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border, width: 1.2),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: silentItems.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: _border),
                itemBuilder: (context, index) {
                  final item = silentItems[index];
                  return _buildVehicleCardRow(
                    item: item,
                    title: '${item.shortCode} · no signal',
                    subtitle:
                        '${item.timeLeftLabel} · ${_formatLastSeen(item.lastUpdatedAt)} · ${item.customerName}',
                    showQuickToggle: false,
                  );
                },
              ),
            ),
          ],
        ],
        const SizedBox(height: 12),

        Text(
          _buildWalkInFootnote(data.untrackedWalkIns) +
              ((data.noSignal.isNotEmpty && silentItems.isEmpty)
                  ? '\n\nNo recent GPS signal from ${data.noSignal.join(', ')}.'
                  : ''),
          style: const TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
  }

  Widget _legendChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _dark,
            ),
          ),
        ],
      ),
    );
  }

  String _formatLastSeen(DateTime? dt) {
    if (dt == null) return 'No fix yet';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return 'Last seen ${diff.inMinutes}m ago';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return 'Last seen $h:$m';
  }

  String _buildWalkInFootnote(List<String> walkIns) {
    if (walkIns.isEmpty) {
      return 'Walk-in rentals are not GPS-tracked. Tap a live row to center on the map, tap Sim to run a route simulation, or tap Route to view breadcrumbs.';
    }
    if (walkIns.length == 1) {
      return '${walkIns.first} (walk-in) is not tracked and does not appear on the map.';
    }
    return '${walkIns.join(', ')} (walk-ins) are not tracked and do not appear on the map.';
  }

  /// Bicycle icon for bicycles, scooter icon for scooters.
  IconData _markerIcon(String title) => title.toLowerCase().contains('scooter')
      ? Icons.electric_scooter
      : Icons.pedal_bike;

  Color _stateColor(String state) => switch (state) {
        'outside' => _outsideColor,
        'near' => _nearColor,
        'no_signal' => _noSignalColor,
        _ => _insideColor,
      };

  String _stateBadge(String state) => switch (state) {
        'outside' => 'OUT',
        'near' => 'NEAR',
        'no_signal' => 'NO SIGNAL',
        _ => 'IN',
      };

  Widget _buildVehicleMarker(TrackedVehicleMapItem item) {
    final icon = _markerIcon(item.vehicleTitle);
    final accent = _stateColor(item.geofenceState);
    final isOutside = item.geofenceState == 'outside';
    final isNear = item.geofenceState == 'near';

    final bgColor = isOutside || isNear ? Colors.white : _dark;
    final fgColor = isOutside || isNear ? accent : Colors.white;
    final label = isOutside
        ? '${item.shortCode} · OUT'
        : (isNear ? '${item.shortCode} · NEAR' : item.shortCode);

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: isOutside || isNear ? accent : _insideColor,
            width: isOutside || isNear ? 2.2 : 1.5,
          ),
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
            Icon(icon, size: 15, color: fgColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: fgColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVehicleCardRow({
    required TrackedVehicleMapItem item,
    required String title,
    required String subtitle,
    required bool showQuickToggle,
  }) {
    final accent = _stateColor(item.geofenceState);
    final isSimThis = _simulatingRentalId == item.rentalId;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _dark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _stateBadge(item.geofenceState),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                height: 30,
                child: OutlinedButton.icon(
                  onPressed: () => _openRouteHistory(item),
                  icon: const Icon(Icons.route_rounded, size: 14, color: _dark),
                  label: const Text(
                    'Route',
                    style: TextStyle(
                      color: _dark,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: _border, width: 1.1),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 30,
                child: OutlinedButton.icon(
                  onPressed: _updating
                      ? null
                      : () {
                          if (isSimThis) {
                            _stopSimulation(showBanner: true);
                          } else {
                            _showSimSheet(item);
                          }
                        },
                  icon: Icon(
                    isSimThis ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    size: 15,
                    color: isSimThis ? _outsideColor : _dark,
                  ),
                  label: Text(
                    isSimThis ? 'Stop' : 'Sim',
                    style: TextStyle(
                      color: isSimThis ? _outsideColor : _dark,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: isSimThis ? _outsideColor : _dark,
                      width: 1.1,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              if (showQuickToggle)
                SizedBox(
                  height: 30,
                  child: OutlinedButton(
                    onPressed:
                        _updating ? null : () => _toggleVehicleGeofence(item),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _dark, width: 1.1),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      item.isOutsideGeofence ? 'Return IN' : 'Move OUT',
                      style: const TextStyle(
                        color: _dark,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
