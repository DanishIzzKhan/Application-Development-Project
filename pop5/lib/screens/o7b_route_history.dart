import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/owner_api.dart';

/// O7b Route History screen for a single rental (ADP-64).
/// Displays recorded GPS breadcrumbs from `rental_locations` overlaid on
/// the current shop geofence boundary.
class O7bRouteHistoryScreen extends StatefulWidget {
  final String rentalId;
  final String vehicleTitle;
  final String? customerName;

  const O7bRouteHistoryScreen({
    super.key,
    required this.rentalId,
    required this.vehicleTitle,
    this.customerName,
  });

  @override
  State<O7bRouteHistoryScreen> createState() => _O7bRouteHistoryScreenState();
}

class _O7bRouteHistoryScreenState extends State<O7bRouteHistoryScreen> {
  static const Distance _geoDistance = Distance();
  final MapController _mapController = MapController();

  bool _loading = true;
  bool _refreshing = false;
  bool _mapReady = false;
  String? _error;
  RouteHistoryData? _data;
  int? _selectedIndex;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final hasData = _data != null;
    setState(() {
      if (hasData) {
        _refreshing = true;
      } else {
        _loading = true;
        _mapReady = false;
      }
      _error = null;
    });

    try {
      final result = await OwnerApi.fetchRouteHistory(widget.rentalId);
      if (!mounted) {
        return;
      }
      setState(() {
        _data = result;
        _loading = false;
        _refreshing = false;
        if (_selectedIndex != null && _selectedIndex! >= result.points.length) {
          _selectedIndex = null;
        }
      });
      if (_mapReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _fitToRoute(result);
        });
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      if (hasData) {
        setState(() {
          _refreshing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not refresh route history: $e')),
        );
      } else {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  void _fitToRoute(RouteHistoryData data) {
    if (!_mapReady || !mounted) {
      return;
    }
    if (data.points.isEmpty) {
      _mapController.move(data.parkCenter, 15.0);
      return;
    }

    final coords = <LatLng>[
      data.parkCenter,
      for (final p in data.points) p.position,
    ];

    double minLat = coords.first.latitude;
    double maxLat = coords.first.latitude;
    double minLng = coords.first.longitude;
    double maxLng = coords.first.longitude;
    for (final c in coords) {
      if (c.latitude < minLat) minLat = c.latitude;
      if (c.latitude > maxLat) maxLat = c.latitude;
      if (c.longitude < minLng) minLng = c.longitude;
      if (c.longitude > maxLng) maxLng = c.longitude;
    }

    if ((maxLat - minLat).abs() < 0.0001 && (maxLng - minLng).abs() < 0.0001) {
      _mapController.move(coords.first, 16.0);
      return;
    }

    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: coords,
        padding: const EdgeInsets.all(42),
        maxZoom: 17.5,
      ),
    );
  }

  void _selectPoint(int index, RoutePoint point) {
    setState(() {
      _selectedIndex = index;
    });
    if (_mapReady) {
      _mapController.move(point.position, 17.0);
    }
  }

  double _computeDistanceKm(RouteHistoryData data) {
    if (data.distanceKm > 0) {
      return data.distanceKm;
    }
    if (data.points.length < 2) {
      return 0.0;
    }
    double totalMeters = 0.0;
    for (int i = 1; i < data.points.length; i++) {
      totalMeters += _geoDistance.as(
        LengthUnit.Meter,
        data.points[i - 1].position,
        data.points[i].position,
      );
    }
    return totalMeters / 1000.0;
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

  Color _stateColor(String state) {
    switch (state) {
      case 'outside':
        return const Color(0xFFDC2626);
      case 'near':
        return const Color(0xFFD97706);
      case 'no_signal':
        return const Color(0xFF6B7280);
      default:
        return const Color(0xFF16A34A);
    }
  }

  Color _stateBgColor(String state) {
    switch (state) {
      case 'outside':
        return const Color(0xFFFEE2E2);
      case 'near':
        return const Color(0xFFFEF3C7);
      case 'no_signal':
        return const Color(0xFFF3F4F6);
      default:
        return const Color(0xFFDCFCE7);
    }
  }

  String _stateLabel(String state) {
    switch (state) {
      case 'outside':
        return 'Outside';
      case 'near':
        return 'Near boundary';
      case 'no_signal':
        return 'No signal';
      default:
        return 'Inside';
    }
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatDateShort(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  String _formatDistance(double? meters) {
    if (meters == null) {
      return '-';
    }
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  String _formatSpan(List<RoutePoint> points) {
    if (points.length < 2) {
      return '-';
    }
    final diff = points.last.recordedAt.difference(points.first.recordedAt);
    if (diff.isNegative) {
      return '-';
    }
    if (diff.inHours > 0) {
      return '${diff.inHours}h ${diff.inMinutes % 60}m';
    }
    if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ${diff.inSeconds % 60}s';
    }
    return '${diff.inSeconds}s';
  }

  List<Polyline> _buildPolylines(List<RoutePoint> points) {
    if (points.length < 2) {
      return const [];
    }
    final segments = <Polyline>[];
    for (int i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final curr = points[i];
      final state = _worseState(prev.geofenceState, curr.geofenceState);
      segments.add(
        Polyline(
          points: [prev.position, curr.position],
          strokeWidth: 4.5,
          color: _stateColor(state),
        ),
      );
    }
    return segments;
  }

  List<Marker> _buildMarkers(RouteHistoryData data) {
    final points = data.points;
    final markers = <Marker>[
      Marker(
        point: data.parkCenter,
        width: 30,
        height: 30,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF2563EB),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(
            Icons.storefront_rounded,
            size: 16,
            color: Colors.white,
          ),
        ),
      ),
    ];

    for (int i = 0; i < points.length; i++) {
      final pt = points[i];
      final isSelected = _selectedIndex == i;
      final isStart = i == 0;
      final isEnd = i == points.length - 1 && points.length > 1;
      final color = _stateColor(pt.geofenceState);

      if (isSelected) {
        markers.add(
          Marker(
            point: pt.position,
            width: 32,
            height: 32,
            child: GestureDetector(
              onTap: () => _selectPoint(i, pt),
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 6,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        );
      } else if (isStart || isEnd) {
        markers.add(
          Marker(
            point: pt.position,
            width: 26,
            height: 26,
            child: GestureDetector(
              onTap: () => _selectPoint(i, pt),
              child: Container(
                decoration: BoxDecoration(
                  color: isStart ? const Color(0xFF16A34A) : color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  isStart ? 'S' : 'E',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        markers.add(
          Marker(
            point: pt.position,
            width: 14,
            height: 14,
            child: GestureDetector(
              onTap: () => _selectPoint(i, pt),
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ),
          ),
        );
      }
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      widget.rentalId,
      if (widget.customerName != null && widget.customerName!.trim().isNotEmpty)
        widget.customerName!.trim(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.vehicleTitle,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              subtitleParts.join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh route',
            onPressed: (_loading || _refreshing) ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: Color(0xFFDC2626),
              ),
              const SizedBox(height: 12),
              Text(
                'Failed to load route history',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final data = _data!;
    final points = data.points;
    final distanceKm = _computeDistanceKm(data);
    final outsideCount =
        points.where((p) => p.geofenceState == 'outside').length;
    final hasSimulated = points.any((p) => p.isSimulated);

    return Column(
      children: [
        if (_refreshing) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          flex: 5,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: points.isNotEmpty
                      ? points.last.position
                      : data.parkCenter,
                  initialZoom: 15.0,
                  onMapReady: () {
                    _mapReady = true;
                    _fitToRoute(data);
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.pop5.app',
                  ),
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: data.parkCenter,
                        radius: data.geofenceRadiusMeters,
                        useRadiusInMeter: true,
                        color: const Color(0x182563EB),
                        borderColor: const Color(0xFF2563EB),
                        borderStrokeWidth: 2,
                      ),
                      if (data.geofenceRadiusMeters > 100)
                        CircleMarker(
                          point: data.parkCenter,
                          radius: data.geofenceRadiusMeters - 100,
                          useRadiusInMeter: true,
                          color: const Color(0x00000000),
                          borderColor: const Color(0x99D97706),
                          borderStrokeWidth: 1.5,
                        ),
                    ],
                  ),
                  PolylineLayer(polylines: _buildPolylines(points)),
                  MarkerLayer(markers: _buildMarkers(data)),
                ],
              ),
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _legendPill('Inside', const Color(0xFF16A34A)),
                    _legendPill('Near', const Color(0xFFD97706)),
                    _legendPill('Outside', const Color(0xFFDC2626)),
                  ],
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: FloatingActionButton.small(
                  heroTag: null,
                  tooltip: 'Fit route to map',
                  onPressed: () => _fitToRoute(data),
                  child: const Icon(Icons.my_location_rounded),
                ),
              ),
              if (points.isEmpty)
                Positioned(
                  left: 16,
                  right: 68,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE6FFFFFF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: const Text(
                      'No GPS breadcrumbs recorded for this rental yet.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _buildSummaryBar(
          distanceKm: distanceKm,
          pointCount: points.length,
          outsideCount: outsideCount,
          spanLabel: _formatSpan(points),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              const Text(
                'Route timeline',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(width: 8),
              if (points.isNotEmpty)
                Text(
                  _formatDateShort(points.first.recordedAt),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              const Spacer(),
              if (hasSimulated)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Simulated',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6D28D9),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: points.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Run the GPS simulator or record a live ride to see breadcrumb points here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF6B7280)),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: points.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final pt = points[index];
                    final isSelected = _selectedIndex == index;
                    final color = _stateColor(pt.geofenceState);
                    final bg = _stateBgColor(pt.geofenceState);

                    return InkWell(
                      onTap: () => _selectPoint(index, pt),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFEFF6FF)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        _formatTime(pt.recordedAt),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (pt.isSimulated) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEDE9FE),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: const Text(
                                            'SIM',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF6D28D9),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_formatDistance(pt.distanceMeters)} from center · '
                                    '${pt.lat.toStringAsFixed(5)}, ${pt.lng.toStringAsFixed(5)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF6B7280),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _stateLabel(pt.geofenceState),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSummaryBar({
    required double distanceKm,
    required int pointCount,
    required int outsideCount,
    required String spanLabel,
  }) {
    final breachColor =
        outsideCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF16A34A);
    final breachValue = outsideCount > 0 ? '$outsideCount pts' : 'None';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF9FAFB),
        border: Border(
          top: BorderSide(color: Color(0xFFE5E7EB)),
          bottom: BorderSide(color: Color(0xFFE5E7EB)),
        ),
      ),
      child: Row(
        children: [
          _statTile('Distance', '${distanceKm.toStringAsFixed(2)} km'),
          _statTile('Points', '$pointCount'),
          _statTile('Outside', breachValue, valueColor: breachColor),
          _statTile('Span', spanLabel),
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, {Color? valueColor}) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: valueColor ?? const Color(0xFF111827),
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
