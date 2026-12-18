import '../theme.dart';
import '../widgets/bike_loader.dart';
import '../widgets/friendly_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../services/owner_api.dart';

class O7LiveMapScreen extends StatefulWidget {
  const O7LiveMapScreen({super.key});

  @override
  State<O7LiveMapScreen> createState() => _O7LiveMapScreenState();
}

class _O7LiveMapScreenState extends State<O7LiveMapScreen> {
  static const Color _dark = AppColors.ink;
  static const Color _muted = AppColors.text2;
  static const Color _border = AppColors.divider;

  final MapController _mapController = MapController();
  RealtimeChannel? _vehicleChannel;

  OwnerLiveMapData? _data;
  bool _loading = true;
  bool _updating = false;
  String? _error;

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
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await OwnerApi.fetchLiveMapData();
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  void _focusOnVehicle(TrackedVehicleMapItem item) {
    _mapController.move(item.position, 15.8);
  }

  void _recenterPark() {
    final center = _data?.parkCenter ?? const LatLng(1.5605, 103.6385);
    _mapController.move(center, 15.0);
  }

  Future<void> _toggleVehicleGeofence(TrackedVehicleMapItem item) async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      final nextOutside = !item.isOutsideGeofence;
      await OwnerApi.setVehicleGeofenceDemoPosition(
        item: item,
        placeOutside: nextOutside,
      );
      if (!mounted) return;
      _showTopBanner(
        title: nextOutside
            ? 'Geofence breach simulated'
            : 'Vehicle returned to campus',
        message: nextOutside
            ? '${item.shortCode} crossed outside UTM Campus (alert logged)'
            : '${item.shortCode} returned inside UTM Campus geofence',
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

  @override
  Widget build(BuildContext context) {
    final trackedCount = _data?.trackedVehicles.length ?? 0;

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
        title: Text('Live map', style: inter(22, weight: FontWeight.w800, color: Colors.white)),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                '$trackedCount tracked',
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
            onPressed: _loading ? null : () => _loadMap(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: Colors.transparent),
        ),
      ),
      body: RefreshIndicator(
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
              : _error != null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 80),
                      child: Center(
                        child: Column(
                          children: [
                            Text(
                              'Failed to load live map:\n$_error',
                              textAlign: TextAlign.center,
                              style:
                                  const TextStyle(color: _muted, fontSize: 13),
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

  Widget _buildContent() {
    final data = _data!;
    final tracked = data.trackedVehicles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_bannerTitle != null) _buildTopBanner(),

        // Real Interactive OpenStreetMap + 500m UTM Campus Geofence Circle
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
                  initialZoom: 15.0,
                  minZoom: 12.0,
                  maxZoom: 18.5,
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
                        radius: data.geofenceRadiusMeters,
                        useRadiusInMeter: true,
                        color: _dark.withValues(alpha: 0.08),
                        borderColor: _dark,
                        borderStrokeWidth: 2.0,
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
                          width: 112,
                          height: 40,
                          child: GestureDetector(
                            onTap: () => _focusOnVehicle(item),
                            child: item.isOutsideGeofence
                                ? _buildOutsideMapMarker(item.shortCode,
                                    _markerIcon(item.vehicleTitle))
                                : _buildInsideMapMarker(item.shortCode,
                                    _markerIcon(item.vehicleTitle)),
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
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.gps_fixed, size: 13, color: _dark),
                      SizedBox(width: 5),
                      Text(
                        'UTM Campus · 500m geofence',
                        style: TextStyle(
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
        const SizedBox(height: 16),

        // Tracked Vehicles Bounded List
        if (tracked.isEmpty)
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
                final distText = '${item.distanceMeters.round()}m from campus';
                final statusText = item.isOutsideGeofence
                    ? '${item.shortCode} · outside campus'
                    : '${item.shortCode} · inside campus';
                return InkWell(
                  onTap: () => _focusOnVehicle(item),
                  child: _buildVehicleStatusRow(
                    title: statusText,
                    subtitle:
                        '${item.timeLeftLabel} · $distText · ${item.customerName}',
                    isOut: item.isOutsideGeofence,
                    onSimulateTap: () => _toggleVehicleGeofence(item),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 12),

        Text(
          _buildWalkInFootnote(data.untrackedWalkIns) +
              (data.noSignal.isEmpty
                  ? ''
                  : '\n\nNo recent GPS signal from ${data.noSignal.join(', ')}. The customer\'s phone has not sent a location in the last 2 minutes (app closed, location off or no permission).'),
          style: const TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
  }

  String _buildWalkInFootnote(List<String> walkIns) {
    if (walkIns.isEmpty) {
      return 'Walk-in rentals are not GPS-tracked. Tap a vehicle row to center on map, or tap Move OUT / IN to test geofence breach alerts.';
    }
    if (walkIns.length == 1) {
      return '${walkIns.first} (walk-in) is not tracked and does not appear on the map.';
    }
    return '${walkIns.join(', ')} (walk-ins) are not tracked and do not appear on the map.';
  }

  /// Bicycle icon for bicycles, scooter icon for scooters.
  IconData _markerIcon(String title) =>
      title.toLowerCase().contains('scooter')
          ? Icons.electric_scooter
          : Icons.pedal_bike;

  Widget _buildInsideMapMarker(String code, IconData icon) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: _dark,
          borderRadius: BorderRadius.circular(28),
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
            Icon(icon, size: 16, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              code,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOutsideMapMarker(String code, IconData icon) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: _dark, width: 2.2),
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
            Icon(icon, size: 15, color: _dark),
            const SizedBox(width: 4),
            Text(
              '$code · OUT',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: _dark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVehicleStatusRow({
    required String title,
    required String subtitle,
    bool isOut = false,
    required VoidCallback onSimulateTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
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
          if (isOut) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _dark,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'OUT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          SizedBox(
            height: 30,
            child: OutlinedButton(
              onPressed: _updating ? null : onSimulateTap,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: _dark, width: 1.1),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                isOut ? 'Return IN' : 'Move OUT',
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
    );
  }
}
