import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/customer.dart';
import '../models/receipt.dart';
import '../models/rental.dart';
import '../models/vehicle.dart';
import 'api.dart';
import 'maintenance_model.dart';
import 'receipt_pdf.dart';

/// Aggregated KPI and chart data for O2 Owner Home Dashboard (ADP-130).
class OwnerDashboardData {
  final int availableCount;
  final int onRentalCount;
  final int waitingPaymentCount;
  final int underRepairCount;
  final double monthRevenue;
  final double todayRevenue;
  final List<double> dailyBarHeights;
  final int unreadAlertCount;
  final String latestAlertTitle;
  final int aiMaintenanceCount;

  const OwnerDashboardData({
    required this.availableCount,
    required this.onRentalCount,
    required this.waitingPaymentCount,
    required this.underRepairCount,
    required this.monthRevenue,
    required this.todayRevenue,
    required this.dailyBarHeights,
    required this.unreadAlertCount,
    required this.latestAlertTitle,
    required this.aiMaintenanceCount,
  });
}

/// Time-slot usage item for O14 Reports.
class BusyHourStat {
  final String label;
  final int count;
  final double ratio;

  const BusyHourStat({
    required this.label,
    required this.count,
    required this.ratio,
  });
}

/// Vehicle usage item for O14 Reports.
class VehicleUsageStat {
  final String vehicleTitle;
  final int rentalCount;

  const VehicleUsageStat({
    required this.vehicleTitle,
    required this.rentalCount,
  });
}

/// Aggregated analytics data for O14 Reports & Revenue Analytics (ADP-137).
class OwnerReportsData {
  final double totalRevenue;
  final int rentalCount;
  final List<double> dailyBarHeights;
  final int peakBarIndex;
  final List<BusyHourStat> busiestHours;
  final List<VehicleUsageStat> mostUsedVehicles;

  const OwnerReportsData({
    required this.totalRevenue,
    required this.rentalCount,
    required this.dailyBarHeights,
    required this.peakBarIndex,
    required this.busiestHours,
    required this.mostUsedVehicles,
  });
}

/// Ranked maintenance priority item for O12 AI Maintenance (ADP-135).
class MaintenancePriorityItem {
  final String vehicleId;
  final String vehicleTitle;
  final String priority; // 'HIGH' | 'MEDIUM' | 'LOW'
  final double riskScore; // 0.0 - 1.0
  final String description;
  final bool isUnderRepair;
  final bool isInspected;

  const MaintenancePriorityItem({
    required this.vehicleId,
    required this.vehicleTitle,
    required this.priority,
    required this.riskScore,
    required this.description,
    required this.isUnderRepair,
    required this.isInspected,
  });

  MaintenancePriorityItem copyWith({
    String? priority,
    double? riskScore,
    String? description,
    bool? isUnderRepair,
    bool? isInspected,
  }) {
    return MaintenancePriorityItem(
      vehicleId: vehicleId,
      vehicleTitle: vehicleTitle,
      priority: priority ?? this.priority,
      riskScore: riskScore ?? this.riskScore,
      description: description ?? this.description,
      isUnderRepair: isUnderRepair ?? this.isUnderRepair,
      isInspected: isInspected ?? this.isInspected,
    );
  }
}

/// Failed auto-charge item for O11 Payments (ADP-134).
class FailedPaymentItem {
  final String paymentId;
  final String rentalId;
  final String title;
  final String reason;
  final double amount;

  const FailedPaymentItem({
    required this.paymentId,
    required this.rentalId,
    required this.title,
    required this.reason,
    required this.amount,
  });
}

/// Counter/pending payment item for O11 Payments (ADP-134).
class PendingPaymentItem {
  final String? paymentId;
  final String rentalId;
  final String rentalStatus;
  final String title;
  final String subtitle;
  final double amount;
  final String preferredMethod;

  const PendingPaymentItem({
    this.paymentId,
    required this.rentalId,
    required this.rentalStatus,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.preferredMethod,
  });
}

/// Completed payment row for O11 Payments (ADP-134).
class CompletedPaymentItem {
  final String id;
  final String title;
  final String subtitle;
  final bool isAuto;

  const CompletedPaymentItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isAuto,
  });
}

/// Selectable rental option for manual cash payment recording in O11.
class PaymentRentalOption {
  final String rentalId;
  final String rentalStatus;
  final String label;
  final double suggestedAmount;

  const PaymentRentalOption({
    required this.rentalId,
    required this.rentalStatus,
    required this.label,
    required this.suggestedAmount,
  });
}

/// Aggregated payment dashboard data for O11 Payments (ADP-134).
class OwnerPaymentsData {
  final double todayRevenue;
  final double monthRevenue;
  final List<FailedPaymentItem> failedCharges;
  final List<PendingPaymentItem> waitingConfirmation;
  final List<CompletedPaymentItem> recentPayments;
  final List<PaymentRentalOption> rentalOptions;

  const OwnerPaymentsData({
    required this.todayRevenue,
    required this.monthRevenue,
    required this.failedCharges,
    required this.waitingConfirmation,
    required this.recentPayments,
    required this.rentalOptions,
  });
}

/// Tracked active vehicle item for O7 Live Map & Geofence (ADP-131).
class TrackedVehicleMapItem {
  final String rentalId;
  final String vehicleId;
  final String shortCode;
  final String vehicleTitle;
  final String customerName;
  final double lat;
  final double lng;
  final double distanceMeters;
  final bool isOutsideGeofence;
  final String geofenceState; // 'inside' | 'near' | 'outside' | 'no_signal'
  final DateTime? lastUpdatedAt;
  final String timeLeftLabel;

  const TrackedVehicleMapItem({
    required this.rentalId,
    required this.vehicleId,
    required this.shortCode,
    required this.vehicleTitle,
    required this.customerName,
    required this.lat,
    required this.lng,
    required this.distanceMeters,
    required this.isOutsideGeofence,
    this.geofenceState = 'inside',
    this.lastUpdatedAt,
    required this.timeLeftLabel,
  });

  bool get isNearBoundary => geofenceState == 'near';
  bool get hasNoSignal => geofenceState == 'no_signal';
  LatLng get position => LatLng(lat, lng);
}

/// Aggregated live map and geofence state for O7 (ADP-131).
class OwnerLiveMapData {
  final double parkLat;
  final double parkLng;
  final double geofenceRadiusMeters;
  final List<TrackedVehicleMapItem> trackedVehicles;
  final List<String> untrackedWalkIns;

  /// Tracked rentals whose phone has not sent a recent position.
  final List<String> noSignal;

  /// Full records for no-signal rentals so O7 can still open route history.
  final List<TrackedVehicleMapItem> noSignalItems;

  const OwnerLiveMapData({
    required this.parkLat,
    required this.parkLng,
    required this.geofenceRadiusMeters,
    required this.trackedVehicles,
    required this.untrackedWalkIns,
    this.noSignal = const [],
    this.noSignalItems = const [],
  });

  LatLng get parkCenter => LatLng(parkLat, parkLng);
}

/// Single GPS breadcrumb for O7b Route History (ADP-64).
class RoutePoint {
  final double lat;
  final double lng;
  final double? distanceMeters;
  final String geofenceState;
  final bool isSimulated;
  final DateTime recordedAt;

  const RoutePoint({
    required this.lat,
    required this.lng,
    this.distanceMeters,
    required this.geofenceState,
    required this.isSimulated,
    required this.recordedAt,
  });

  LatLng get position => LatLng(lat, lng);
}

/// Route history payload for one rental (ADP-64).
class RouteHistoryData {
  final LatLng parkCenter;
  final double geofenceRadiusMeters;
  final double distanceKm;
  final List<RoutePoint> points;

  const RouteHistoryData({
    required this.parkCenter,
    required this.geofenceRadiusMeters,
    required this.distanceKm,
    required this.points,
  });
}

/// Customer-reported issue item for O13 Service History (ADP-136).
class CustomerReportItem {
  final String title;
  final String subtitle;

  const CustomerReportItem({
    required this.title,
    required this.subtitle,
  });
}

/// Completed service log item for O13 Service History (ADP-136).
class ServiceLogItem {
  final String id;
  final String workDone;
  final String dateLabel;

  const ServiceLogItem({
    required this.id,
    required this.workDone,
    required this.dateLabel,
  });
}

/// Aggregated service and repair data for O13 Service History (ADP-136).
class VehicleServiceData {
  final String? vehicleId;
  final String vehicleTitle;
  final bool isUnderRepair;
  final List<CustomerReportItem> customerReports;
  final List<ServiceLogItem> serviceHistory;

  const VehicleServiceData({
    required this.vehicleId,
    required this.vehicleTitle,
    required this.isUnderRepair,
    required this.customerReports,
    required this.serviceHistory,
  });
}

/// Owner-side calls to Supabase (rentals, counter payment, start, returned).
/// The database functions check that the signed-in user has role 'owner'.
class OwnerApi {
  static final _hex = RegExp(r'^[0-9a-fA-F]{8,64}$');

  /// Columns O3 / O5 need: the booking, its vehicle and the app customer.
  static const _rentalSelect =
      '*, vehicles(id, type, display_name), users(username, full_name, ic_front_path, ic_back_path)';

  // ---------- O2 Home Dashboard (ADP-130) ----------

  static Future<OwnerDashboardData> fetchDashboardData() async {
    try {
      final vehicleRows =
          await supabase.from('vehicles').select('id, status, is_active');
      int available = 0;
      int underRepair = 0;
      for (final v in vehicleRows) {
        if (v['is_active'] == false) continue;
        final status = (v['status'] ?? '').toString();
        if (status == 'Available') {
          available++;
        } else if (status == 'Under repair' || status == 'Maintenance') {
          underRepair++;
        }
      }

      final rentalRows = await supabase
          .from('rentals')
          .select('id, status')
          .inFilter(
              'status', ['pending_payment', 'ready', 'checked_in', 'active']);
      int onRental = 0;
      int waitingPayment = 0;
      for (final r in rentalRows) {
        final status = (r['status'] ?? '').toString();
        if (status == 'checked_in' || status == 'active') {
          onRental++;
        } else if (status == 'pending_payment') {
          waitingPayment++;
        }
      }

      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final fourteenDaysAgo = todayStart.subtract(const Duration(days: 13));
      final dailyTotals = List<double>.filled(14, 0.0);
      double monthRevenue = 0.0;
      double todayRevenue = 0.0;

      try {
        final paymentRows = await supabase
            .from('payments')
            .select('amount, status, created_at, paid_at')
            .eq('status', 'completed');

        for (final p in paymentRows) {
          final amount = double.tryParse(p['amount']?.toString() ?? '') ?? 0.0;
          final rawDate = (p['paid_at'] ?? p['created_at'])?.toString();
          if (rawDate == null) continue;
          final dt = DateTime.parse(rawDate).toLocal();

          if (dt.year == now.year && dt.month == now.month) {
            monthRevenue += amount;
          }
          if (dt.year == now.year &&
              dt.month == now.month &&
              dt.day == now.day) {
            todayRevenue += amount;
          }

          final dayDate = DateTime(dt.year, dt.month, dt.day);
          final diff = dayDate.difference(fourteenDaysAgo).inDays;
          if (diff >= 0 && diff < 14) {
            dailyTotals[diff] += amount;
          }
        }
      } catch (e) {
        debugPrint('Dashboard payments query fallback: $e');
      }

      final barHeights = _normalizeBarHeights(dailyTotals);

      final alerts = await Api.fetchOwnerAlerts();
      final unreadAlerts =
          alerts.where((a) => a is Map && a['read_at'] == null).toList();
      final latestTitle = unreadAlerts.isNotEmpty
          ? (unreadAlerts.first['title']?.toString() ?? 'New alert')
          : 'All clear';

      // "X vehicles should be inspected soon": run the AI now so the count
      // is up to date, and count only HIGH / MEDIUM vehicles that are not
      // already under repair or inspected (ADP-214).
      int aiCount = 0;
      try {
        final aiItems =
            await fetchAiMaintenancePriorities(syncPredictions: false);
        aiCount = aiItems
            .where((i) =>
                i.priority != 'LOW' && !i.isUnderRepair && !i.isInspected)
            .length;
      } catch (e) {
        debugPrint('Dashboard AI predictions fallback: $e');
      }

      return OwnerDashboardData(
        availableCount: available,
        onRentalCount: onRental,
        waitingPaymentCount: waitingPayment,
        underRepairCount: underRepair,
        monthRevenue: monthRevenue,
        todayRevenue: todayRevenue,
        dailyBarHeights: barHeights,
        unreadAlertCount: unreadAlerts.length,
        latestAlertTitle: latestTitle,
        aiMaintenanceCount: aiCount,
      );
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: using sample dashboard data. $e');
        return _sampleDashboardData;
      }
      rethrow;
    }
  }

  static List<double> _normalizeBarHeights(List<double> totals) {
    double maxVal = 0.0;
    for (final v in totals) {
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) {
      return List<double>.filled(totals.length, 14.0);
    }
    return totals.map((v) {
      if (v <= 0) return 14.0;
      final scaled = 14.0 + (v / maxVal) * 54.0;
      return scaled.clamp(14.0, 68.0);
    }).toList();
  }

  static OwnerDashboardData get _sampleDashboardData =>
      const OwnerDashboardData(
        availableCount: 8,
        onRentalCount: 4,
        waitingPaymentCount: 2,
        underRepairCount: 1,
        monthRevenue: 1420,
        todayRevenue: 180,
        dailyBarHeights: [
          24,
          38,
          30,
          52,
          44,
          62,
          36,
          30,
          56,
          42,
          48,
          36,
          42,
          68,
        ],
        unreadAlertCount: 3,
        latestAlertTitle: 'Scooter S02 left Kulai Park',
        aiMaintenanceCount: 2,
      );

  // ---------- O7 Live Map & Geofence (ADP-131) ----------

  static const double _parkCenterLat = 1.5605;
  static const double _parkCenterLng = 103.6385;
  static const double _parkGeofenceRadiusMeters = 800.0;
  static const Distance _geoDistance = Distance();

  static Future<OwnerLiveMapData> fetchLiveMapData() async {
    try {
      final now = DateTime.now();
      // Geofence centre and radius come from shop_settings (falls back to
      // the UTM Campus test area if the columns are not there yet).
      var centerLat = _parkCenterLat;
      var centerLng = _parkCenterLng;
      var radius = _parkGeofenceRadiusMeters;
      try {
        final s = await supabase
            .from('shop_settings')
            .select('geofence_lat, geofence_lng, geofence_radius_meters')
            .eq('id', 1)
            .maybeSingle();
        centerLat = (s?['geofence_lat'] as num?)?.toDouble() ?? centerLat;
        centerLng = (s?['geofence_lng'] as num?)?.toDouble() ?? centerLng;
        radius = (s?['geofence_radius_meters'] as num?)?.toDouble() ?? radius;
      } catch (e) {
        debugPrint('Geofence settings not loaded, using defaults: $e');
      }
      final parkCenter = LatLng(centerLat, centerLng);
      final List<String> noSignal = [];
      final List<TrackedVehicleMapItem> noSignalItems = [];

      final rentalRows = await supabase
          .from('rentals')
          .select('*, vehicles(*), users(username, full_name)')
          .inFilter(
              'status', ['checked_in', 'active']).order('scheduled_start_time');

      final List<TrackedVehicleMapItem> tracked = [];
      final List<String> untracked = [];

      for (final raw in rentalRows) {
        final r = Map<String, dynamic>.from(raw as Map);
        final rId = (r['id'] ?? '').toString();
        final isWalkIn = r['is_walk_in'] == true;
        final isTracked =
            r['is_tracked'] == null ? !isWalkIn : r['is_tracked'] == true;

        final vMap = r['vehicles'] as Map?;
        final vId = (r['vehicle_id'] ?? vMap?['id'] ?? '').toString();
        final shortCode = _shortVehicleCode(vId);
        final vehicleTitle = vMap != null ? _vehicleTitle(vMap) : shortCode;
        final customerName = _paymentCustomerName(r);

        if (!isTracked) {
          if (shortCode.isNotEmpty && !untracked.contains(shortCode)) {
            untracked.add(shortCode);
          }
          continue;
        }

        final rawEnd = r['scheduled_end_time']?.toString();
        final timeLeft = rawEnd != null
            ? _formatRemainingDuration(DateTime.parse(rawEnd).toLocal(), now)
            : 'Active';

        // Real position only. No recent fix = "no signal" (never a fake dot),
        // but kept in noSignalItems so the owner can still view history.
        final lat = double.tryParse(vMap?['lat']?.toString() ?? '');
        final lng = double.tryParse(vMap?['lng']?.toString() ?? '');
        final seen =
            DateTime.tryParse(vMap?['location_updated_at']?.toString() ?? '');
        final fresh = seen != null &&
            now.difference(seen.toLocal()) < const Duration(minutes: 2);
        if (lat == null || lng == null || !fresh) {
          if (shortCode.isNotEmpty && !noSignal.contains(shortCode)) {
            noSignal.add(shortCode);
          }
          final lastDist = (lat != null && lng != null)
              ? _geoDistance.as(LengthUnit.Meter, parkCenter, LatLng(lat, lng))
              : 0.0;
          noSignalItems.add(TrackedVehicleMapItem(
            rentalId: rId,
            vehicleId: vId,
            shortCode: shortCode,
            vehicleTitle: vehicleTitle,
            customerName: customerName,
            lat: lat ?? centerLat,
            lng: lng ?? centerLng,
            distanceMeters: lastDist,
            isOutsideGeofence: false,
            geofenceState: 'no_signal',
            lastUpdatedAt: seen?.toLocal(),
            timeLeftLabel: timeLeft,
          ));
          continue;
        }

        final dist = _geoDistance.as(
          LengthUnit.Meter,
          parkCenter,
          LatLng(lat, lng),
        );
        final isOutside = dist > radius;
        final geoState = isOutside
            ? 'outside'
            : (dist > (radius - 100).clamp(0.0, double.infinity)
                ? 'near'
                : 'inside');

        tracked.add(TrackedVehicleMapItem(
          rentalId: rId,
          vehicleId: vId,
          shortCode: shortCode,
          vehicleTitle: vehicleTitle,
          customerName: customerName,
          lat: lat,
          lng: lng,
          distanceMeters: dist,
          isOutsideGeofence: isOutside,
          geofenceState: geoState,
          lastUpdatedAt: seen.toLocal(),
          timeLeftLabel: timeLeft,
        ));
      }

      // Show outside vehicles first, then near-boundary, then inside.
      int rank(TrackedVehicleMapItem item) => switch (item.geofenceState) {
            'outside' => 0,
            'near' => 1,
            _ => 2,
          };
      tracked.sort((a, b) {
        final cmp = rank(a).compareTo(rank(b));
        if (cmp != 0) return cmp;
        return a.shortCode.compareTo(b.shortCode);
      });

      return OwnerLiveMapData(
        parkLat: centerLat,
        parkLng: centerLng,
        geofenceRadiusMeters: radius,
        trackedVehicles: tracked,
        untrackedWalkIns: untracked,
        noSignal: noSignal,
        noSignalItems: noSignalItems,
      );
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: using sample live map data. $e');
        return _sampleLiveMapData;
      }
      rethrow;
    }
  }

  /// Loads recorded GPS breadcrumbs and distance for O7b Route History (ADP-64).
  static Future<RouteHistoryData> fetchRouteHistory(String rentalId) async {
    var centerLat = _parkCenterLat;
    var centerLng = _parkCenterLng;
    var radius = _parkGeofenceRadiusMeters;
    try {
      final s = await supabase
          .from('shop_settings')
          .select('geofence_lat, geofence_lng, geofence_radius_meters')
          .eq('id', 1)
          .maybeSingle();
      centerLat = (s?['geofence_lat'] as num?)?.toDouble() ?? centerLat;
      centerLng = (s?['geofence_lng'] as num?)?.toDouble() ?? centerLng;
      radius = (s?['geofence_radius_meters'] as num?)?.toDouble() ?? radius;
    } catch (_) {}

    double distanceKm = 0.0;
    try {
      final r = await supabase
          .from('rentals')
          .select('distance_km')
          .eq('id', rentalId)
          .maybeSingle();
      distanceKm = (r?['distance_km'] as num?)?.toDouble() ?? 0.0;
    } catch (_) {}

    final rows = await supabase
        .from('rental_locations')
        .select(
            'lat, lng, distance_m, geofence_state, is_simulated, recorded_at')
        .eq('rental_id', rentalId)
        .order('recorded_at', ascending: true)
        .order('id', ascending: true);

    final List<RoutePoint> points = [];
    for (final m in rows) {
      points.add(RoutePoint(
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        distanceMeters: (m['distance_m'] as num?)?.toDouble(),
        geofenceState: (m['geofence_state'] ?? 'inside').toString(),
        isSimulated: m['is_simulated'] == true,
        recordedAt:
            DateTime.tryParse(m['recorded_at']?.toString() ?? '')?.toLocal() ??
                DateTime.now(),
      ));
    }

    return RouteHistoryData(
      parkCenter: LatLng(centerLat, centerLng),
      geofenceRadiusMeters: radius,
      distanceKm: distanceKm,
      points: points,
    );
  }

  static String _shortVehicleCode(String vehicleId) {
    final clean = vehicleId.trim();
    if (clean.isEmpty) return 'VH';
    return clean.replaceAll('-', '');
  }

  static String _formatRemainingDuration(DateTime end, DateTime now) {
    final diff = end.difference(now);
    if (diff.isNegative) {
      final overdueMins = diff.abs().inMinutes;
      return overdueMins <= 1 ? 'Overdue 1 min' : 'Overdue $overdueMins mins';
    }
    final hours = diff.inHours;
    final mins = (diff.inMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$mins left';
  }

  static OwnerLiveMapData get _sampleLiveMapData => const OwnerLiveMapData(
        parkLat: _parkCenterLat,
        parkLng: _parkCenterLng,
        geofenceRadiusMeters: _parkGeofenceRadiusMeters,
        trackedVehicles: [
          TrackedVehicleMapItem(
            rentalId: 'sample-1',
            vehicleId: 'SC-02',
            shortCode: 'SC02',
            vehicleTitle: 'Scooter SC-02',
            customerName: 'mei_ling',
            lat: 1.6430,
            lng: 103.6265,
            distanceMeters: 802,
            isOutsideGeofence: true,
            timeLeftLabel: '0:25 left',
          ),
          TrackedVehicleMapItem(
            rentalId: 'sample-2',
            vehicleId: 'BK-01',
            shortCode: 'BK01',
            vehicleTitle: 'Bicycle BK-01',
            customerName: 'ahmad_rides',
            lat: 1.6384,
            lng: 103.6210,
            distanceMeters: 87,
            isOutsideGeofence: false,
            timeLeftLabel: '1:42 left',
          ),
        ],
        untrackedWalkIns: ['BK04'],
      );

  // ---------- O11 Payments & Cash Recording (ADP-134) ----------

  static Future<OwnerPaymentsData> fetchPaymentsData() async {
    try {
      final now = DateTime.now();

      final paymentRows = await supabase
          .from('payments')
          .select(
              'id, rental_id, payment_method, payment_type, is_auto, amount, status, failure_reason, receipt_no, created_at, paid_at, rentals(id, status, is_walk_in, walk_in_name, vehicles(id, type, display_name), users(username, full_name))')
          .order('created_at', ascending: false)
          .limit(100);

      double todayRevenue = 0.0;
      double monthRevenue = 0.0;
      final List<FailedPaymentItem> failedCharges = [];
      final List<PendingPaymentItem> waitingConfirmation = [];
      final List<CompletedPaymentItem> recentPayments = [];
      final Set<String> pendingRentalIds = {};
      final Map<String, double> pendingAmountByRental = {};

      for (final raw in paymentRows) {
        final p = Map<String, dynamic>.from(raw as Map);
        final id = (p['id'] ?? '').toString();
        final rId = (p['rental_id'] ?? '').toString();
        final status = (p['status'] ?? '').toString().toLowerCase();
        final method = (p['payment_method'] ?? 'Cash').toString();
        final type = (p['payment_type'] ?? 'upfront').toString().toLowerCase();
        final isAuto = p['is_auto'] == true;
        final amount = double.tryParse(p['amount']?.toString() ?? '') ?? 0.0;

        final rentalMap = p['rentals'] as Map?;
        final vMap = rentalMap?['vehicles'] as Map?;
        final vehicleTitle = vMap != null
            ? _vehicleTitle(vMap)
            : (rId.isNotEmpty ? 'Booking $rId' : 'Vehicle');
        final customerName = _paymentCustomerName(rentalMap);
        final rentalStatus =
            (rentalMap?['status'] ?? '').toString().toLowerCase();

        // A booking that was cancelled or expired never took this payment, so
        // it is neither "waiting confirmation" nor a failed charge.
        if ((status == 'pending' || status == 'failed') &&
            (rentalStatus == 'cancelled' || rentalStatus == 'expired') &&
            (type == 'upfront' || type == 'extension')) {
          continue;
        }

        if (status == 'completed') {
          final rawTs = (p['paid_at'] ?? p['created_at'])?.toString();
          String datePrefix = '';
          if (rawTs != null) {
            final dt = DateTime.parse(rawTs).toLocal();
            datePrefix = '${formatDate(dt)} · ';
            if (dt.year == now.year && dt.month == now.month) {
              monthRevenue += amount;
              if (dt.day == now.day) {
                todayRevenue += amount;
              }
            }
          }

          if (recentPayments.length < 25) {
            final title = (type == 'late' || type == 'late_charge')
                ? '$vehicleTitle · late charge'
                : (type == 'extension'
                    ? '$vehicleTitle · extension'
                    : '$vehicleTitle · $customerName');
            recentPayments.add(CompletedPaymentItem(
              id: id,
              title: title,
              subtitle:
                  '$datePrefix${_formatPaymentMethod(method)} · RM ${amount.toStringAsFixed(2)}',
              isAuto: isAuto,
            ));
          }
        } else if (status == 'failed') {
          final reason = (p['failure_reason'] ?? '').toString().trim();
          failedCharges.add(FailedPaymentItem(
            paymentId: id,
            rentalId: rId,
            title: '$vehicleTitle · $customerName',
            reason: reason.isNotEmpty ? reason : 'Auto-charge failed',
            amount: amount,
          ));
        } else if (status == 'pending') {
          if (rId.isNotEmpty) {
            pendingRentalIds.add(rId);
            pendingAmountByRental[rId] = amount;
          }
          final typeLabel = type == 'extension'
              ? 'Extension payment'
              : (type == 'late_block' ||
                      type == 'late' ||
                      type == 'late_charge')
                  ? 'Late charge · customer pays in the app (or confirm cash)'
                  : 'Pay at counter';
          waitingConfirmation.add(PendingPaymentItem(
            paymentId: id,
            rentalId: rId,
            rentalStatus: rentalStatus,
            title: '$vehicleTitle · $customerName',
            subtitle: '$typeLabel · RM ${amount.toStringAsFixed(2)}',
            amount: amount,
            preferredMethod: method,
          ));
        }
      }

      final rentalRows = await supabase
          .from('rentals')
          .select(
              '*, vehicles(id, type, display_name), users(username, full_name)')
          .order('scheduled_start_time', ascending: false)
          .limit(30);

      final List<PaymentRentalOption> rentalOptions = [];

      for (final raw in rentalRows) {
        final r = Map<String, dynamic>.from(raw as Map);
        final rId = (r['id'] ?? '').toString();
        final rStatus = (r['status'] ?? '').toString().toLowerCase();
        if (rId.isEmpty || rStatus == 'cancelled' || rStatus == 'expired') continue;

        final vMap = r['vehicles'] as Map?;
        final vehicleTitle = vMap != null ? _vehicleTitle(vMap) : 'Vehicle';
        final customerName = _paymentCustomerName(r);
        final pendingAmt = pendingAmountByRental[rId] ?? 0.0;

        if (rStatus == 'pending_payment' && !pendingRentalIds.contains(rId)) {
          waitingConfirmation.add(PendingPaymentItem(
            paymentId: null,
            rentalId: rId,
            rentalStatus: rStatus,
            title: '$vehicleTitle · $customerName',
            subtitle: pendingAmt > 0
                ? 'Pay at counter · RM ${pendingAmt.toStringAsFixed(2)}'
                : 'Pay at counter',
            amount: pendingAmt,
            preferredMethod: 'Cash',
          ));
        }

        rentalOptions.add(PaymentRentalOption(
          rentalId: rId,
          rentalStatus: rStatus,
          label: '$rId · $vehicleTitle ($customerName)',
          suggestedAmount: pendingAmt,
        ));
      }

      return OwnerPaymentsData(
        todayRevenue: todayRevenue,
        monthRevenue: monthRevenue,
        failedCharges: failedCharges,
        waitingConfirmation: waitingConfirmation,
        recentPayments: recentPayments,
        rentalOptions: rentalOptions,
      );
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: using sample payments data. $e');
        return _samplePaymentsData;
      }
      rethrow;
    }
  }

  static Future<void> collectFailedPayment({
    required String paymentId,
    required String method,
  }) async {
    final uid = supabase.auth.currentUser?.id;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updated = await supabase
        .from('payments')
        .update({
          'status': 'completed',
          'payment_method': method,
          'failure_reason': null,
          if (uid != null) 'confirmed_by': uid,
          'paid_at': nowIso,
        })
        .eq('id', paymentId)
        .select('id');
    if (updated.isEmpty) {
      throw Exception('Permission denied or payment record not found');
    }
  }

  static Future<void> confirmPendingPaymentItem({
    String? paymentId,
    required String rentalId,
    required String rentalStatus,
    required String method,
  }) async {
    final uid = supabase.auth.currentUser?.id;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    if (rentalStatus == 'pending_payment' && rentalId.isNotEmpty) {
      await confirmPayment(rentalId, method);
    }

    if (paymentId != null && paymentId.isNotEmpty) {
      final updated = await supabase
          .from('payments')
          .update({
            'status': 'completed',
            'payment_method': method,
            if (uid != null) 'confirmed_by': uid,
            'paid_at': nowIso,
          })
          .eq('id', paymentId)
          .select('id');
      if (updated.isEmpty) {
        throw Exception('Permission denied or payment record not found');
      }
    }
  }

  static Future<void> recordCashPayment({
    required String rentalId,
    required String rentalStatus,
    required double amount,
    String paymentType = 'upfront',
  }) async {
    final uid = supabase.auth.currentUser?.id;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    if (rentalStatus == 'pending_payment') {
      await confirmPayment(rentalId, 'Cash');
    }

    final existingPending = await supabase
        .from('payments')
        .select('id')
        .eq('rental_id', rentalId)
        .eq('status', 'pending')
        .limit(1);

    if (existingPending.isNotEmpty) {
      await supabase.from('payments').update({
        'payment_method': 'Cash',
        'amount': amount,
        'status': 'completed',
        'is_auto': false,
        if (uid != null) 'confirmed_by': uid,
        'paid_at': nowIso,
      }).eq('id', existingPending.first['id']);
      return;
    }

    if (rentalStatus != 'pending_payment') {
      await supabase.from('payments').insert({
        'rental_id': rentalId,
        if (uid != null) 'confirmed_by': uid,
        'payment_method': 'Cash',
        'payment_type': paymentType,
        'is_auto': false,
        'amount': amount,
        'status': 'completed',
        'created_at': nowIso,
        'paid_at': nowIso,
      });
    }
  }

  static String _paymentCustomerName(Map? rentalMap) {
    if (rentalMap == null) return 'Customer';
    if (rentalMap['is_walk_in'] == true) {
      final walkIn = (rentalMap['walk_in_name'] ?? '').toString().trim();
      return walkIn.isNotEmpty ? walkIn : 'Walk-in';
    }
    final userMap = rentalMap['users'] as Map?;
    final username = (userMap?['username'] ?? '').toString().trim();
    if (username.isNotEmpty) return username;
    final fullName = (userMap?['full_name'] ?? '').toString().trim();
    return fullName.isNotEmpty ? fullName : 'Customer';
  }

  static String _formatPaymentMethod(String method) {
    switch (method.trim()) {
      case 'TnG':
        return "Touch 'n Go";
      default:
        return method;
    }
  }

  static OwnerPaymentsData get _samplePaymentsData => const OwnerPaymentsData(
        todayRevenue: 180,
        monthRevenue: 1420,
        failedCharges: [
          FailedPaymentItem(
            paymentId: 'sample-fail-1',
            rentalId: 'RNT-10035',
            title: 'Scooter S02 · mei_ling',
            reason: 'Card declined',
            amount: 10.00,
          ),
        ],
        waitingConfirmation: [
          PendingPaymentItem(
            paymentId: 'sample-pend-1',
            rentalId: 'RNT-10046',
            rentalStatus: 'pending_payment',
            title: 'Scooter S01 · ahmad_rides',
            subtitle: 'Pay at counter · RM 30.00',
            amount: 30.00,
            preferredMethod: 'Cash',
          ),
        ],
        recentPayments: [
          CompletedPaymentItem(
            id: 'sample-1',
            title: 'Scooter S02 · late charge',
            subtitle: 'Card · RM 10.00',
            isAuto: true,
          ),
          CompletedPaymentItem(
            id: 'sample-2',
            title: 'Bicycle B02 · ahmad_rides',
            subtitle: "Touch 'n Go · RM 24.00",
            isAuto: false,
          ),
        ],
        rentalOptions: [],
      );

  // ---------- O12 AI Maintenance Priority (ADP-135) ----------

  static Future<List<MaintenancePriorityItem>> fetchAiMaintenancePriorities({
    bool syncPredictions = true,
  }) async {
    try {
      final vehicleRows = await supabase
          .from('vehicles')
          .select('id, type, status, is_active')
          .eq('is_active', true)
          .order('id');

      final Map<String, DateTime> lastServiceAt = {};
      try {
        final serviceRows = await supabase
            .from('maintenance_logs')
            .select(
                'vehicle_id, rental_id, log_type, status, resolved_at, created_at')
            .eq('status', 'resolved');
        for (final row in serviceRows) {
          final vId = (row['vehicle_id'] ?? '').toString();
          final rentalId = row['rental_id']?.toString();
          if (vId.isEmpty || (rentalId != null && rentalId.isNotEmpty))
            continue;

          final rawTs = (row['resolved_at'] ?? row['created_at'])?.toString();
          if (rawTs == null) continue;
          final dt = DateTime.parse(rawTs).toLocal();
          final prev = lastServiceAt[vId];
          if (prev == null || dt.isAfter(prev)) {
            lastServiceAt[vId] = dt;
          }
        }
      } catch (e) {
        debugPrint('AI maintenance service logs read fallback: $e');
      }

      final rentalRows = await supabase.from('rentals').select(
          'id, vehicle_id, status, blocks_booked, scheduled_start_time, distance_km');

      final Map<String, String> rentalToVehicle = {};
      final Map<String, int> rentalCounts = {};
      final Map<String, int> totalMinutes = {};
      // GPS distance since the last service (ADP-227). Walk-ins are not
      // tracked, so their rentals add 0 km.
      final Map<String, double> totalKm = {};
      // First rental since the last service: used for "days since service"
      // when a vehicle has never been serviced (ADP-199).
      final Map<String, DateTime> firstRentalAt = {};

      for (final r in rentalRows) {
        final rId = (r['id'] ?? '').toString();
        final vId = (r['vehicle_id'] ?? '').toString();
        final status = (r['status'] ?? '').toString().toLowerCase();
        if (vId.isEmpty || status == 'cancelled') continue;

        if (rId.isNotEmpty) rentalToVehicle[rId] = vId;

        final lastService = lastServiceAt[vId];
        final rawStart = r['scheduled_start_time']?.toString();
        final startDt =
            rawStart == null ? null : DateTime.parse(rawStart).toLocal();
        if (lastService != null && startDt != null) {
          if (!startDt.isAfter(lastService)) continue;
        }
        if (startDt != null) {
          final first = firstRentalAt[vId];
          if (first == null || startDt.isBefore(first)) {
            firstRentalAt[vId] = startDt;
          }
        }

        rentalCounts[vId] = (rentalCounts[vId] ?? 0) + 1;
        final blocks = (r['blocks_booked'] as num?)?.toInt() ?? 1;
        totalMinutes[vId] =
            (totalMinutes[vId] ?? 0) + (blocks * OwnerRental.blockMinutes);
        final km = (r['distance_km'] as num?)?.toDouble() ?? 0;
        totalKm[vId] = (totalKm[vId] ?? 0) + km;
      }

      final Map<String, int> issueCounts = {};
      final Map<String, String> latestIssueNote = {};
      try {
        final checkRows = await supabase
            .from('vehicle_condition_checks')
            .select('rental_id, condition, notes, stage, recorded_at')
            .neq('condition', 'Good');
        for (final c in checkRows) {
          final rId = (c['rental_id'] ?? '').toString();
          final vId = rentalToVehicle[rId];
          if (vId == null || vId.isEmpty) continue;

          final lastService = lastServiceAt[vId];
          final rawRec = c['recorded_at']?.toString();
          if (lastService != null && rawRec != null) {
            final recDt = DateTime.parse(rawRec).toLocal();
            if (!recDt.isAfter(lastService)) continue;
          }

          issueCounts[vId] = (issueCounts[vId] ?? 0) + 1;
          final note = (c['notes'] ?? c['condition'] ?? '').toString().trim();
          if (note.isNotEmpty && !latestIssueNote.containsKey(vId)) {
            latestIssueNote[vId] = note;
          }
        }
      } catch (e) {
        debugPrint('AI maintenance condition checks fallback: $e');
      }

      // Customer reports from C11 "Report a problem" since the last
      // service: a separate input of the model (ADP-235).
      final Map<String, int> reportCounts = {};
      final Map<String, String> latestReportNote = {};
      try {
        final reportRows = await supabase
            .from('maintenance_logs')
            .select('vehicle_id, issue_description, created_at')
            .eq('log_type', 'customer_report')
            .order('created_at', ascending: false);
        for (final row in reportRows) {
          final vId = (row['vehicle_id'] ?? '').toString();
          if (vId.isEmpty) continue;
          final lastService = lastServiceAt[vId];
          final rawAt = row['created_at']?.toString();
          if (lastService != null && rawAt != null) {
            final at = DateTime.parse(rawAt).toLocal();
            if (!at.isAfter(lastService)) continue; // fixed already
          }
          reportCounts[vId] = (reportCounts[vId] ?? 0) + 1;
          final note = (row['issue_description'] ?? '')
              .toString()
              .replaceFirst(RegExp(r'^Problems:\s*'), '')
              .split('\n')
              .first
              .trim();
          if (note.isNotEmpty && !latestReportNote.containsKey(vId)) {
            latestReportNote[vId] = note;
          }
        }
      } catch (e) {
        debugPrint('AI maintenance customer reports fallback: $e');
      }

      final Map<String, Map<String, dynamic>> existingPreds = {};
      try {
        final predRows =
            await supabase.from('maintenance_predictions').select().limit(100);
        for (final row in predRows) {
          final vId = (row['vehicle_id'] ?? '').toString();
          if (vId.isNotEmpty) {
            existingPreds[vId] = Map<String, dynamic>.from(row as Map);
          }
        }
      } catch (e) {
        debugPrint('AI maintenance predictions read fallback: $e');
      }

      final List<MaintenancePriorityItem> items = [];

      for (final v in vehicleRows) {
        final vId = (v['id'] ?? '').toString();
        if (vId.isEmpty) continue;
        // Bubble sticks are not ridden, so the model does not cover them.
        final type = (v['type'] ?? '').toString().toLowerCase();
        if (type.contains('bubble')) continue;
        final isBicycle = type.contains('bicycle');
        final title = _vehicleTitle(v);
        final rawStatus = (v['status'] ?? '').toString();
        final isUnderRepair =
            rawStatus == 'Under repair' || rawStatus == 'Maintenance';

        final rentals = rentalCounts[vId] ?? 0;
        final mins = totalMinutes[vId] ?? 0;
        final hours = mins / 60.0;
        final km = totalKm[vId] ?? 0;
        final issues = issueCounts[vId] ?? 0;
        final reports = reportCounts[vId] ?? 0;
        // Safety rules below use every problem: owner-found + customer.
        final problems = issues + reports;
        final lastService = lastServiceAt[vId];

        final existing = existingPreds[vId];
        final predStatus = (existing?['status'] ?? '').toString().toLowerCase();
        final isInspected =
            predStatus == 'inspected' || predStatus == 'resolved';

        // Days since last service (or since its first rental if it has
        // never been serviced).
        final since = lastService ?? firstRentalAt[vId];
        final days =
            since == null ? 0 : DateTime.now().difference(since).inDays;

        // AI: chance of a breakdown in the next 7 days, from the model
        // trained on simulated data (learned weights, ADP-199).
        double score = MaintenanceModel.breakdownChance(
          rentals: rentals,
          rideHours: hours,
          km: km,
          issues: issues,
          reports: reports,
          daysSinceService: days < 0 ? 0 : days,
          isBicycle: isBicycle,
        );
        // Owner already inspected it: lower the risk.
        if (isInspected && !isUnderRepair) {
          score = (score * 0.45).clamp(0.0, 0.45);
        }

        // Badge follows the AI chance (HIGH 50%+, MEDIUM 20%+). Under
        // repair and reported issues are safety rules on top (ADP-214).
        final aiPriority = score >= MaintenanceModel.highChance
            ? 'HIGH'
            : (score >= MaintenanceModel.mediumChance ? 'MEDIUM' : 'LOW');
        final String priority;
        if (aiPriority == 'HIGH' ||
            isUnderRepair ||
            (problems >= 2 && !isInspected)) {
          priority = 'HIGH';
        } else if (aiPriority == 'MEDIUM' ||
            (problems == 1 && !isInspected)) {
          priority = 'MEDIUM';
        } else {
          priority = 'LOW';
        }
        // True when the badge comes from the issues rule, not the AI %.
        final badgeFromIssues =
            !isUnderRepair && priority != aiPriority && problems > 0;

        final List<String> parts = [
          // Already being repaired: a breakdown chance makes no sense.
          isUnderRepair
              ? 'Under repair now'
              : '${(score * 100).round()}% chance of breakdown in 7 days',
        ];
        if (rentals > 0) {
          final hrsText = hours >= 1
              ? ' (${hours.toStringAsFixed(hours % 1 == 0 ? 0 : 1)} ride hrs'
                  '${km >= 0.1 ? ', ${km.toStringAsFixed(1)} km' : ''})'
              : '';
          parts.add(
              '$rentals ${rentals == 1 ? 'rental' : 'rentals'}$hrsText since last service');
        }
        if (issues > 0) {
          final note = latestIssueNote[vId];
          // e.g. "HIGH: 2 issues reported (brakes loose)" when the issues
          // rule, not the AI %, decided the badge.
          final why = badgeFromIssues ? '$priority: ' : '';
          final what = '$issues ${issues == 1 ? 'issue' : 'issues'} reported';
          parts.add(note != null && note.isNotEmpty
              ? '$why$what ($note)'
              : '$why$what');
        }
        if (reports > 0) {
          final note = latestReportNote[vId];
          // Only say why once, if the issues line above didn't.
          final why = badgeFromIssues && issues == 0 ? '$priority: ' : '';
          final what =
              '$reports customer ${reports == 1 ? 'report' : 'reports'}';
          parts.add(note != null && note.isNotEmpty
              ? '$why$what ($note)'
              : '$why$what');
        }
        if (parts.length == 1) {
          if (lastService != null) {
            parts.add('Recently serviced · low usage');
          } else if (isInspected) {
            parts.add('Recently inspected · low usage');
          } else {
            parts.add('Low usage · good condition');
          }
        }

        items.add(MaintenancePriorityItem(
          vehicleId: vId,
          vehicleTitle: title,
          priority: priority,
          riskScore: score,
          description: parts.join(' · '),
          isUnderRepair: isUnderRepair,
          isInspected: isInspected,
        ));
      }

      // Under repair first, then highest breakdown chance first.
      items.sort((a, b) {
        if (a.isUnderRepair != b.isUnderRepair) {
          return a.isUnderRepair ? -1 : 1;
        }
        return b.riskScore.compareTo(a.riskScore);
      });

      if (syncPredictions && items.isNotEmpty) {
        await _syncMaintenancePredictions(items, existingPreds);
      }

      return items;
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: using sample AI maintenance items. $e');
        return _sampleMaintenanceItems;
      }
      rethrow;
    }
  }

  static Future<void> _syncMaintenancePredictions(
    List<MaintenancePriorityItem> items,
    Map<String, Map<String, dynamic>> existingPreds,
  ) async {
    try {
      for (final item in items) {
        final existing = existingPreds[item.vehicleId];
        final nextStatus = item.isUnderRepair
            ? 'in_progress'
            : (item.isInspected
                ? 'inspected'
                : (item.priority == 'LOW' ? 'resolved' : 'pending'));

        final payload = {
          'vehicle_id': item.vehicleId,
          'priority': item.priority,
          'risk_score': double.parse(item.riskScore.toStringAsFixed(2)),
          'reason': item.description,
          'status': nextStatus,
        };

        if (existing != null && existing['id'] != null) {
          await supabase
              .from('maintenance_predictions')
              .update(payload)
              .eq('id', existing['id']);
        } else if (item.priority != 'LOW') {
          await supabase.from('maintenance_predictions').insert(payload);
        }
      }
    } catch (e) {
      debugPrint('Sync maintenance_predictions skipped: $e');
    }
  }

  static Future<void> markVehicleUnderRepair(String vehicleId) async {
    await setVehicleUnderRepair(vehicleId, true);
  }

  static Future<void> toggleVehicleInspected(
    String vehicleId,
    bool inspected,
  ) async {
    try {
      final newStatus = inspected ? 'inspected' : 'pending';
      final updated = await supabase
          .from('maintenance_predictions')
          .update({'status': newStatus})
          .eq('vehicle_id', vehicleId)
          .select('id');

      if (updated.isEmpty && inspected) {
        await supabase.from('maintenance_predictions').insert({
          'vehicle_id': vehicleId,
          'priority': 'MEDIUM',
          'risk_score': 0.35,
          'reason': 'Inspected by owner',
          'status': 'inspected',
        });
      }
    } catch (e) {
      debugPrint('Toggle vehicle inspected skipped: $e');
    }
  }

  static List<MaintenancePriorityItem> get _sampleMaintenanceItems => const [
        MaintenancePriorityItem(
          vehicleId: 'BK-03',
          vehicleTitle: 'Bicycle BK-03',
          priority: 'HIGH',
          riskScore: 0.85,
          description:
              '19 rentals (6.3 ride hrs) since last service · 1 issue reported',
          isUnderRepair: false,
          isInspected: false,
        ),
        MaintenancePriorityItem(
          vehicleId: 'SC-01',
          vehicleTitle: 'Scooter SC-01',
          priority: 'MEDIUM',
          riskScore: 0.54,
          description: '8 rentals (4 ride hrs) since last service',
          isUnderRepair: false,
          isInspected: false,
        ),
        MaintenancePriorityItem(
          vehicleId: 'BK-01',
          vehicleTitle: 'Bicycle BK-01',
          priority: 'LOW',
          riskScore: 0.20,
          description: 'Low usage · good condition',
          isUnderRepair: false,
          isInspected: false,
        ),
      ];

  // ---------- O13 Service History & Repair Status (ADP-136) ----------

  static Future<VehicleServiceData> fetchVehicleServiceData({
    String? vehicleId,
    required String vehicleName,
    bool fallbackUnderRepair = false,
  }) async {
    try {
      String? resolvedId = vehicleId;
      String resolvedTitle = vehicleName;
      bool isUnderRepair = fallbackUnderRepair;

      final vehicleRows =
          await supabase.from('vehicles').select('id, type, status');
      Map<String, dynamic>? matchedVehicle;
      for (final row in vehicleRows) {
        final vMap = Map<String, dynamic>.from(row as Map);
        final id = (vMap['id'] ?? '').toString();
        final title = _vehicleTitle(vMap);
        if (resolvedId != null && resolvedId.isNotEmpty) {
          if (id.toLowerCase() == resolvedId.toLowerCase()) {
            matchedVehicle = vMap;
            break;
          }
        } else if (title.toLowerCase() == vehicleName.toLowerCase() ||
            vehicleName.toLowerCase().contains(id.toLowerCase())) {
          matchedVehicle = vMap;
          break;
        }
      }

      if (matchedVehicle != null) {
        resolvedId = (matchedVehicle['id'] ?? '').toString();
        resolvedTitle = _vehicleTitle(matchedVehicle);
        final st = (matchedVehicle['status'] ?? '').toString();
        isUnderRepair = st == 'Under repair' || st == 'Maintenance';
      }

      if (resolvedId == null || resolvedId.isEmpty) {
        return VehicleServiceData(
          vehicleId: null,
          vehicleTitle: resolvedTitle,
          isUnderRepair: isUnderRepair,
          customerReports: const [],
          serviceHistory: const [],
        );
      }

      final logRows = await supabase
          .from('maintenance_logs')
          .select(
              'id, vehicle_id, rental_id, log_type, issue_description, status, created_at, resolved_at, rentals(walk_in_name, is_walk_in, users(username, full_name))')
          .eq('vehicle_id', resolvedId)
          .order('created_at', ascending: false);

      final List<CustomerReportItem> reports = [];
      final List<ServiceLogItem> history = [];

      for (final raw in logRows) {
        final row = Map<String, dynamic>.from(raw as Map);
        final id = (row['id'] ?? '').toString();
        final rentalId = row['rental_id']?.toString();
        final desc = (row['issue_description'] ?? '').toString().trim();
        final status = (row['status'] ?? '').toString().toLowerCase();

        final rawCreated = row['created_at']?.toString();
        final createdDt = rawCreated != null
            ? DateTime.parse(rawCreated).toLocal()
            : DateTime.now();

        final rawResolved = row['resolved_at']?.toString();
        final resolvedDt = rawResolved != null
            ? DateTime.parse(rawResolved).toLocal()
            : createdDt;

        if (rentalId != null && rentalId.isNotEmpty) {
          final cleanTitle = desc.replaceFirst(
            RegExp(r'^Found at return\s*\([^)]*\):\s*', caseSensitive: false),
            '',
          );
          final rentalMap = row['rentals'] as Map?;
          final userMap = rentalMap?['users'] as Map?;
          final isWalkIn = rentalMap?['is_walk_in'] == true;
          final who = isWalkIn
              ? (rentalMap?['walk_in_name']?.toString() ?? 'walk-in')
              : (userMap?['username']?.toString() ??
                  userMap?['full_name']?.toString() ??
                  'customer');

          reports.add(CustomerReportItem(
            title: cleanTitle.isNotEmpty ? cleanTitle : desc,
            subtitle: '${formatDate(createdDt)} · after rental by $who',
          ));
        } else if (status == 'resolved' || rawResolved != null) {
          history.add(ServiceLogItem(
            id: id,
            workDone: desc.isNotEmpty ? desc : 'General maintenance',
            dateLabel: formatDate(resolvedDt),
          ));
        }
      }

      return VehicleServiceData(
        vehicleId: resolvedId,
        vehicleTitle: resolvedTitle,
        isUnderRepair: isUnderRepair,
        customerReports: reports,
        serviceHistory: history,
      );
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: using sample service history. $e');
        return VehicleServiceData(
          vehicleId: vehicleId ?? 'BK-03',
          vehicleTitle: vehicleName,
          isUnderRepair: fallbackUnderRepair,
          customerReports: const [
            CustomerReportItem(
              title: 'Brakes feel loose',
              subtitle: '10 Nov 2026 · after rental by ahmad_rides',
            ),
          ],
          serviceHistory: const [
            ServiceLogItem(
              id: 'sample-1',
              workDone: 'Replaced tyre',
              dateLabel: '28 Oct 2026',
            ),
            ServiceLogItem(
              id: 'sample-2',
              workDone: 'General check',
              dateLabel: '14 Oct 2026',
            ),
          ],
        );
      }
      rethrow;
    }
  }

  static Future<void> setVehicleUnderRepair(
    String vehicleId,
    bool underRepair,
  ) async {
    final targetStatus = underRepair ? 'Under repair' : 'Available';
    try {
      await supabase
          .from('vehicles')
          .update({'status': targetStatus}).eq('id', vehicleId);
    } catch (_) {
      if (underRepair) {
        await supabase
            .from('vehicles')
            .update({'status': 'Maintenance'}).eq('id', vehicleId);
      } else {
        rethrow;
      }
    }

    try {
      await supabase.from('maintenance_predictions').update({
        'status': underRepair ? 'in_progress' : 'resolved',
      }).eq('vehicle_id', vehicleId);
    } catch (e) {
      debugPrint('Update prediction status skipped: $e');
    }
  }

  static Future<ServiceLogItem> addMaintenanceRecord({
    required String vehicleId,
    required String workDone,
    DateTime? serviceDate,
  }) async {
    final now = DateTime.now();
    final base = serviceDate ?? now;
    final dt = (base.year == now.year &&
            base.month == now.month &&
            base.day == now.day)
        ? now
        : DateTime(base.year, base.month, base.day, 23, 59, 59);
    final iso = dt.toUtc().toIso8601String();
    final uid = supabase.auth.currentUser?.id;

    final inserted = await supabase
        .from('maintenance_logs')
        .insert({
          'vehicle_id': vehicleId,
          if (uid != null) 'reported_by': uid,
          'log_type': 'service',
          'issue_description': workDone,
          'status': 'resolved',
          'created_at': iso,
          'resolved_at': iso,
        })
        .select('id')
        .single();

    try {
      await supabase
          .from('maintenance_logs')
          .update({'status': 'resolved', 'resolved_at': iso})
          .eq('vehicle_id', vehicleId)
          .eq('status', 'pending');
    } catch (e) {
      debugPrint('Resolve pending maintenance_logs skipped: $e');
    }

    try {
      await supabase
          .from('maintenance_predictions')
          .update({'status': 'resolved'}).eq('vehicle_id', vehicleId);
    } catch (e) {
      debugPrint('Resolve maintenance_predictions skipped: $e');
    }

    return ServiceLogItem(
      id: (inserted['id'] ?? '').toString(),
      workDone: workDone,
      dateLabel: formatDate(dt),
    );
  }

  // ---------- O14 Reports & Revenue Analytics (ADP-137) ----------

  static Future<OwnerReportsData> fetchReportsData({
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final rangeStart = DateTime(start.year, start.month, start.day);
      final rangeEnd = DateTime(end.year, end.month, end.day, 23, 59, 59, 999);
      final startUtc = rangeStart.toUtc().toIso8601String();
      final endUtc = rangeEnd.toUtc().toIso8601String();

      final totalDays =
          DateTime(end.year, end.month, end.day).difference(rangeStart).inDays +
              1;
      final bucketCount = totalDays.clamp(1, 14);
      final bucketTotals = List<double>.filled(bucketCount, 0.0);
      double totalRevenue = 0.0;

      final paymentRows = await supabase
          .from('payments')
          .select('amount, status, created_at, paid_at')
          .eq('status', 'completed')
          .gte('created_at', startUtc)
          .lte('created_at', endUtc);

      for (final p in paymentRows) {
        final amount = double.tryParse(p['amount']?.toString() ?? '') ?? 0.0;
        final rawDate = (p['paid_at'] ?? p['created_at'])?.toString();
        if (rawDate == null) continue;
        final dt = DateTime.parse(rawDate).toLocal();
        totalRevenue += amount;

        final dayDate = DateTime(dt.year, dt.month, dt.day);
        final dayOffset = dayDate.difference(rangeStart).inDays;
        if (dayOffset >= 0 && dayOffset < totalDays) {
          final bucketIdx = ((dayOffset * bucketCount) / totalDays)
              .floor()
              .clamp(0, bucketCount - 1);
          bucketTotals[bucketIdx] += amount;
        }
      }

      double maxBucket = 0.0;
      int peakIndex = -1;
      for (int i = 0; i < bucketTotals.length; i++) {
        if (bucketTotals[i] > maxBucket) {
          maxBucket = bucketTotals[i];
          peakIndex = i;
        }
      }
      final barHeights = _normalizeBarHeights(bucketTotals);

      final rentalRows = await supabase
          .from('rentals')
          .select(
              'id, status, scheduled_start_time, vehicle_id, vehicles(id, type, display_name)')
          .gte('scheduled_start_time', startUtc)
          .lte('scheduled_start_time', endUtc);

      int validRentalCount = 0;
      final Map<int, int> slotCounts = {};
      final Map<String, ({String title, int count})> vehicleCounts = {};

      for (final r in rentalRows) {
        final status = (r['status'] ?? '').toString().toLowerCase();
        if (status == 'cancelled') continue;
        validRentalCount++;

        final rawStart = r['scheduled_start_time']?.toString();
        if (rawStart != null) {
          final localStart = DateTime.parse(rawStart).toLocal();
          final slotStart = (localStart.hour ~/ 2) * 2;
          slotCounts[slotStart] = (slotCounts[slotStart] ?? 0) + 1;
        }

        final vMap = r['vehicles'] as Map?;
        final vId = (r['vehicle_id'] ?? vMap?['id'] ?? '').toString();
        if (vId.isNotEmpty) {
          final title = vMap != null ? _vehicleTitle(vMap) : 'Vehicle $vId';
          final prev = vehicleCounts[vId];
          vehicleCounts[vId] = (
            title: title,
            count: (prev?.count ?? 0) + 1,
          );
        }
      }

      final sortedSlots = slotCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final topSlots = sortedSlots.take(3).toList();
      final int maxSlotCount = topSlots.isEmpty ? 0 : topSlots.first.value;
      final busiestHours = topSlots.map((entry) {
        final ratio = maxSlotCount > 0
            ? ((entry.value / maxSlotCount) * 0.85).clamp(0.12, 0.95)
            : 0.0;
        return BusyHourStat(
          label: _formatHourWindow(entry.key),
          count: entry.value,
          ratio: ratio,
        );
      }).toList();

      final sortedVehicles = vehicleCounts.values.toList()
        ..sort((a, b) => b.count.compareTo(a.count));
      final mostUsedVehicles = sortedVehicles
          .take(3)
          .map((v) => VehicleUsageStat(
                vehicleTitle: v.title,
                rentalCount: v.count,
              ))
          .toList();

      return OwnerReportsData(
        totalRevenue: totalRevenue,
        rentalCount: validRentalCount,
        dailyBarHeights: barHeights,
        peakBarIndex: peakIndex,
        busiestHours: busiestHours,
        mostUsedVehicles: mostUsedVehicles,
      );
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: using sample reports data. $e');
        return _sampleReportsData;
      }
      rethrow;
    }
  }

  static String _formatHourWindow(int startHour) {
    String fmt(int h) {
      final normalized = h % 24;
      if (normalized == 0) return '12 AM';
      if (normalized < 12) return '$normalized AM';
      if (normalized == 12) return '12 PM';
      return '${normalized - 12} PM';
    }

    return '${fmt(startHour)} – ${fmt(startHour + 2)}';
  }

  static OwnerReportsData get _sampleReportsData => const OwnerReportsData(
        totalRevenue: 1420,
        rentalCount: 118,
        dailyBarHeights: [
          28,
          42,
          34,
          58,
          46,
          34,
          52,
          68,
          40,
          46,
          32,
          56,
          40,
          52,
        ],
        peakBarIndex: 7,
        busiestHours: [
          BusyHourStat(label: '4 PM – 6 PM', count: 42, ratio: 0.82),
          BusyHourStat(label: '10 AM – 12 PM', count: 31, ratio: 0.62),
          BusyHourStat(label: '6 PM – 8 PM', count: 21, ratio: 0.42),
        ],
        mostUsedVehicles: [
          VehicleUsageStat(vehicleTitle: 'Bicycle B03', rentalCount: 34),
          VehicleUsageStat(vehicleTitle: 'Scooter S02', rentalCount: 29),
        ],
      );

  // ---------- O3 Rentals ----------

  static Future<List<OwnerRental>> fetchOpenRentals() async {
    final rows = await supabase.from('rentals').select(_rentalSelect).inFilter(
        'status', [
      'pending_payment',
      'ready',
      'checked_in',
      'active'
    ]).order('scheduled_start_time');
    final upfront =
        await _upfrontPayments([for (final r in rows) r['id'] as String]);
    return [
      for (final r in rows) OwnerRental.fromMap(r, upfront: upfront[r['id']]),
    ];
  }

  static Future<OwnerRental> fetchRental(String rentalId) async {
    final row = await supabase
        .from('rentals')
        .select(_rentalSelect)
        .eq('id', rentalId)
        .single();
    final upfront = await _upfrontPayments([rentalId]);
    return OwnerRental.fromMap(row, upfront: upfront[rentalId]);
  }

  static Future _upfrontPayments(List<String> rentalIds) async {
    if (rentalIds.isEmpty) return {};
    final rows = await supabase
        .from('payments')
        .select('rental_id, payment_method, gateway_ref')
        .inFilter('rental_id', rentalIds)
        .eq('payment_type', 'upfront')
        .eq('status', 'completed');
    return {for (final p in rows) p['rental_id'] as String: p};
  }

  // ---------- Rental history (ADP-171) ----------

  /// How many rentals the history list loads at a time ("Show more").
  static const historyPageSize = 20;

  /// One page of rentals (app + walk-in), newest first.
  /// [filter]: 'all', 'completed', or 'cancelled' (cancelled + expired).
  /// [day]: only rentals that started on that day (local time).
  static Future<List<RentalHistoryItem>> fetchHistory({
    String filter = 'all',
    DateTime? day,
    int offset = 0,
  }) async {
    var query = supabase.from('rentals').select(_rentalSelect);
    if (filter == 'completed') {
      query = query.eq('status', 'completed');
    } else if (filter == 'cancelled') {
      query = query.inFilter('status', ['cancelled', 'expired']);
    }
    if (day != null) {
      final from = DateTime(day.year, day.month, day.day);
      final to = from.add(const Duration(days: 1));
      query = query
          .gte('scheduled_start_time', from.toUtc().toIso8601String())
          .lt('scheduled_start_time', to.toUtc().toIso8601String());
    }
    final rows = await query
        .order('scheduled_start_time', ascending: false)
        .range(offset, offset + historyPageSize - 1);

    return _historyItems(rows);
  }

  /// Turns `rentals` rows into history items: adds the upfront payment
  /// (online or counter) and the total really paid for each rental.
  static Future<List<RentalHistoryItem>> _historyItems(
      List<dynamic> rows) async {
    final ids = [for (final r in rows) r['id'] as String];
    final upfront = await _upfrontPayments(ids);

    // Money really received for each rental (upfront + late, all methods).
    final paid = <String, double>{};
    if (ids.isNotEmpty) {
      final pays = await supabase
          .from('payments')
          .select('rental_id, amount')
          .inFilter('rental_id', ids)
          .eq('status', 'completed');
      for (final p in pays) {
        final id = p['rental_id'] as String;
        paid[id] = (paid[id] ?? 0) + (p['amount'] as num).toDouble();
      }
    }

    return [
      for (final r in rows)
        RentalHistoryItem(
          rental: OwnerRental.fromMap(r, upfront: upfront[r['id']]),
          paidTotal: paid[r['id']] ?? 0,
          returnedAt: r['actual_end_time'] == null
              ? null
              : DateTime.parse(r['actual_end_time'] as String).toLocal(),
        ),
    ];
  }

  // ---------- Receipt search (ADP-173) ----------

  /// Finds rentals from whatever the owner typed in the search box:
  ///   booking code  36E9D5BD          (customer's pass / receipt / PDF)
  ///   rental ID     RNT-10060 / 10060 (HitPay payment description)
  ///   HitPay ref    a3526eb2-8881-…   (payments.gateway_ref)
  ///   phone         012-345 6789      (walk-in phone or app user's phone)
  ///   name          danish / Ali      (username, full name, walk-in name)
  /// [exact] is true when a code, rental ID or HitPay reference matched,
  /// so the screen can open that receipt straight away.
  static Future<({List<RentalHistoryItem> items, bool exact})> searchRentals(
      String text) async {
    final t = text.trim();
    if (t.isEmpty) return (items: <RentalHistoryItem>[], exact: false);

    final ids = <String>{}; // rental ids found
    var exact = false;
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '');

    // 1. Booking code (8 hex characters), or the long QR token.
    if (_hex.hasMatch(t)) {
      final rows = await supabase
          .from('rentals')
          .select('id')
          .or('booking_code.eq.${t.toUpperCase()},'
              'qr_token.eq.${t.toLowerCase()}');
      for (final r in rows) {
        ids.add(r['id'] as String);
      }
      if (ids.isNotEmpty) exact = true;
    }

    // 2. Rental ID: "RNT-10060", "rnt10060" or just "10060".
    final rnt =
        RegExp(r'^(rnt)?[-\s]?(\d{1,7})$', caseSensitive: false).firstMatch(t);
    if (rnt != null) {
      final rows = await supabase
          .from('rentals')
          .select('id')
          .eq('id', 'RNT-${rnt.group(2)}');
      for (final r in rows) {
        ids.add(r['id'] as String);
        exact = true;
      }
    }

    // 3. HitPay reference (payments.gateway_ref): letters, digits, dashes.
    if (t.length >= 8 &&
        RegExp(r'^[0-9a-zA-Z-]+$').hasMatch(t) &&
        digits.length != t.length) {
      final pays = await supabase
          .from('payments')
          .select('rental_id')
          .ilike('gateway_ref', '${t.toLowerCase()}%')
          .limit(20);
      final before = ids.length;
      for (final p in pays) {
        ids.add(p['rental_id'] as String);
      }
      if (ids.length > before) exact = true;
    }

    // 4. Phone: 9 or more digits, typed in any format.
    if (digits.length >= 9) {
      final pattern = _phonePattern(digits);
      final rows = await supabase
          .from('rentals')
          .select('id')
          .ilike('walk_in_phone', pattern)
          .limit(50);
      for (final r in rows) {
        ids.add(r['id'] as String);
      }
      final users =
          await supabase.from('users').select('id').ilike('phone', pattern);
      await _addRentalsOf(users, ids);
    }

    // 5. Name: walk-in name, app username or full name.
    final name = t.replaceAll(RegExp(r'[,()%*"\\]'), ' ').trim();
    if (!exact && name.length >= 2 && digits.length < 9) {
      final rows = await supabase
          .from('rentals')
          .select('id')
          .ilike('walk_in_name', '%$name%')
          .limit(50);
      for (final r in rows) {
        ids.add(r['id'] as String);
      }
      final users = await supabase
          .from('users')
          .select('id')
          .or('username.ilike."%$name%",full_name.ilike."%$name%"')
          .limit(20);
      await _addRentalsOf(users, ids);
    }

    if (ids.isEmpty) return (items: <RentalHistoryItem>[], exact: false);
    final rows = await supabase
        .from('rentals')
        .select(_rentalSelect)
        .inFilter('id', ids.toList())
        .order('scheduled_start_time', ascending: false)
        .limit(50);
    return (items: await _historyItems(rows), exact: exact);
  }

  /// Adds the rentals of these app customers (rows with `id`) to [ids].
  static Future<void> _addRentalsOf(
      List<dynamic> users, Set<String> ids) async {
    if (users.isEmpty) return;
    final rows = await supabase
        .from('rentals')
        .select('id')
        .inFilter('customer_id', [for (final u in users) u['id'] as String])
        .order('scheduled_start_time', ascending: false)
        .limit(50);
    for (final r in rows) {
      ids.add(r['id'] as String);
    }
  }

  /// "0123456789" / "+60123456789" -> "%1%2%3%4%5%6%7%8%9%": matches the
  /// number however it was saved (012-345 6789, +60 12-345 6789, ...).
  static String _phonePattern(String digits) {
    final core = digits.replaceFirst(RegExp(r'^(60|0)'), '');
    return '%${core.split('').join('%')}%';
  }

  // ---------- Receipt (ADP-172) ----------

  /// Everything the receipt screen shows for one rental: the booking,
  /// every payment (upfront, late, refunds) and the condition checks.
  static Future<RentalReceipt> fetchReceipt(String rentalId) async {
    final row = await supabase
        .from('rentals')
        .select(_rentalSelect)
        .eq('id', rentalId)
        .single();
    final pays = await supabase
        .from('payments')
        .select('id, amount, payment_method, payment_type, status, is_auto, '
            'gateway_ref, failure_reason, created_at, paid_at')
        .eq('rental_id', rentalId)
        .order('created_at');
    final checks = await supabase
        .from('vehicle_condition_checks')
        .select('stage, condition, notes')
        .eq('rental_id', rentalId);

    final upfront = pays.where(
        (p) => p['payment_type'] == 'upfront' && p['status'] == 'completed');
    Map<String, dynamic>? check(String stage) {
      final found = checks.where((c) => c['stage'] == stage);
      return found.isEmpty ? null : found.last;
    }

    DateTime? time(Object? v) =>
        v == null ? null : DateTime.parse(v as String).toLocal();

    return RentalReceipt(
      rental: OwnerRental.fromMap(row,
          upfront: upfront.isEmpty ? null : upfront.first),
      startedAt: time(row['actual_start_time']),
      returnedAt: time(row['actual_end_time']),
      graceMinutes: (row['grace_minutes_at_booking'] as num?)?.toInt() ??
          OwnerRental.graceMinutes,
      payments: [
        for (final p in pays)
          ReceiptPayment(
            type: p['payment_type'] as String? ?? 'upfront',
            amount: (p['amount'] as num).toDouble(),
            method: p['payment_method'] as String?,
            status: p['status'] as String? ?? 'pending',
            isAuto: p['is_auto'] == true,
            gatewayRef: p['gateway_ref'] as String?,
            failureReason: p['failure_reason'] as String?,
            at: time(p['paid_at'] ?? p['created_at']),
          ),
      ],
      pickupCondition: check('pickup')?['condition'] as String?,
      returnCondition: check('return')?['condition'] as String?,
      returnNote: check('return')?['notes'] as String?,
    );
  }

  /// The same receipt PDF the customer downloads after paying (C8):
  /// built by ReceiptPdf from the rental row and its payments.
  static Future<Uint8List> receiptPdf(String rentalId) async {
    final row = await supabase
        .from('rentals')
        .select('*, vehicles(*)')
        .eq('id', rentalId)
        .single();
    final pays = await supabase
        .from('payments')
        .select('amount, payment_type, payment_method, status')
        .eq('rental_id', rentalId);
    final data = ReceiptData.fromRows(Map<String, dynamic>.from(row),
        [for (final p in pays) Map<String, dynamic>.from(p)]);
    return ReceiptPdf.build(data);
  }

  // ---------- O3b Scan booking ----------

  static Future findRental(String value) async {
    final v = value.trim();
    if (!_hex.hasMatch(v)) return null;
    final rows = await supabase
        .from('rentals')
        .select('id, status')
        .or('qr_token.eq.$v,booking_code.eq.${v.toUpperCase()}')
        .limit(1);
    return rows.isEmpty ? null : rows.first;
  }

  // ---------- O5 Start rental ----------

  static Future<void> confirmPayment(String rentalId, String method) async {
    await supabase.rpc('owner_confirm_payment',
        params: {'p_rental_id': rentalId, 'p_method': method});
  }

  static Future<void> startRental(String rentalId, String condition) async {
    await supabase.rpc('owner_start_rental',
        params: {'p_rental_id': rentalId, 'p_condition': condition});
  }

  // ---------- O3 "Returned" ----------

  static Future<void> markReturned(String rentalId) async {
    await supabase
        .rpc('owner_mark_returned', params: {'p_rental_id': rentalId});
  }

  // ---------- O4 Walk-in ----------

  static Future<List<Vehicle>> fetchAvailableVehicles() async {
    final rows = await supabase
        .from('vehicles')
        .select()
        .eq('is_active', true)
        .eq('status', 'Available')
        .order('id');
    return [for (final m in rows) Vehicle.fromMap(m)];
  }

  static Future<OwnerRental> createWalkIn({
    required String name,
    required String phone,
    required Vehicle vehicle,
    required int minutes,
    required String method,
    Uint8List? icFront,
    Uint8List? icBack,
  }) async {
    final row = await supabase
        .from('rentals')
        .insert({
          'vehicle_id': vehicle.id,
          'scheduled_start_time': DateTime.now().toUtc().toIso8601String(),
          'blocks_booked': minutes ~/ OwnerRental.blockMinutes,
          'is_walk_in': true,
          'walk_in_name': name,
          // Saved as +60…, like app customers' phones (ADP-174).
          'walk_in_phone': Api.normalizePhone(phone),
          'is_tracked': false,
        })
        .select('id')
        .single();
    final id = row['id'] as String;

    final paths = <String, String>{};
    final bucket = supabase.storage.from('ic-documents');
    for (final (side, bytes) in [('front', icFront), ('back', icBack)]) {
      if (bytes == null) continue;
      final path = 'walk-in/$id/$side.jpg';
      await bucket.uploadBinary(path, bytes,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'));
      paths['walk_in_ic_${side}_path'] = path;
    }
    if (paths.isNotEmpty) {
      await supabase.from('rentals').update(paths).eq('id', id);
    }

    await confirmPayment(id, method);
    return fetchRental(id);
  }

  // ---------- O3c Customer details ----------

  static Future<CustomerProfile> fetchCustomer(OwnerRental r) async {
    if (r.isWalkIn) {
      final phone = r.walkInPhone ?? '';
      final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
      // Matches the number in any format, also walk-ins saved before
      // numbers were stored as +60… (ADP-174).
      final List<dynamic> past = digits.length < 9
          ? []
          : await supabase
              .from('rentals')
              .select(_historySelect)
              .eq('is_walk_in', true)
              .ilike('walk_in_phone', _phonePattern(digits))
              .neq('id', r.id)
              .eq('status', 'completed')
              .order('scheduled_start_time', ascending: false)
              .limit(20);
      return CustomerProfile(
        displayName: r.customerName.replaceFirst('Walk-in: ', ''),
        phone: phone.isEmpty ? '-' : phone,
        isWalkIn: true,
        rentalCount: past.length,
        history: await _history(past),
      );
    }

    final u =
        await supabase.from('users').select().eq('id', r.customerId!).single();
    final past = await supabase
        .from('rentals')
        .select(_historySelect)
        .eq('customer_id', r.customerId!)
        .eq('status', 'completed')
        .order('scheduled_start_time', ascending: false)
        .limit(20);
    return CustomerProfile(
      displayName: (u['username'] ?? u['full_name'] ?? 'customer').toString(),
      fullName: u['full_name'] as String?,
      phone: (u['phone'] ?? '-').toString(),
      email: u['email'] as String?,
      since: u['created_at'] == null
          ? null
          : DateTime.parse(u['created_at'] as String).toLocal(),
      rentalCount: past.length,
      history: await _history(past),
    );
  }

  static const _historySelect = 'id, scheduled_start_time, scheduled_end_time, '
      'actual_end_time, grace_minutes_at_booking, vehicles(id, type, display_name)';

  static Future<List<PastRental>> _history(List<dynamic> rows) async {
    if (rows.isEmpty) return [];
    final typedRows = [
      for (final r in rows) Map<String, dynamic>.from(r as Map),
    ];
    final checks = await supabase
        .from('vehicle_condition_checks')
        .select('rental_id, condition, notes')
        .inFilter('rental_id', [for (final r in typedRows) r['id'] as String])
        .eq('stage', 'return')
        .neq('condition', 'Good');
    final issues = {for (final c in checks) c['rental_id'] as String: c};

    return [
      for (final r in typedRows) _pastRental(r, issues[r['id']]),
    ];
  }

  static PastRental _pastRental(
      Map<String, dynamic> r, Map<String, dynamic>? issue) {
    final v = r['vehicles'] as Map?;
    final title = v == null ? 'Vehicle' : _vehicleTitle(v);
    final start = DateTime.parse(r['scheduled_start_time'] as String).toLocal();
    final end = DateTime.parse(r['scheduled_end_time'] as String);
    final back = r['actual_end_time'] == null
        ? end
        : DateTime.parse(r['actual_end_time'] as String);
    final lateMin = back.difference(end).inMinutes;
    final grace = (r['grace_minutes_at_booking'] as num?)?.toInt() ?? 5;
    final date = formatDate(start);
    final id = r['id'] as String;

    if (issue != null) {
      final note = (issue['notes'] ?? issue['condition']).toString();
      return PastRental(title, '$date · reported: $note',
          badge: 'ISSUE', rentalId: id);
    }
    if (lateMin > grace) {
      return PastRental(title, '$date · returned $lateMin min late',
          badge: 'LATE', rentalId: id);
    }
    return PastRental(title, '$date · returned on time', rentalId: id);
  }

  // ---------- O8 customer report details (ADP-230) ----------

  /// The customer report behind a "problem reported" alert: the newest
  /// C11 report for [rentalId] made at or before the alert [alertAt].
  /// The photo comes back as a signed link (10 minutes), because
  /// report-photos is private (owners may read it: report_read_own_or_owner).
  static Future<CustomerReportDetails?> fetchCustomerReport({
    required String rentalId,
    DateTime? alertAt,
  }) async {
    var query = supabase
        .from('maintenance_logs')
        .select('id, vehicle_id, rental_id, reported_by, issue_description, '
            'photo_path, status, created_at, vehicles(id, type, display_name)')
        .eq('rental_id', rentalId)
        .eq('log_type', 'customer_report');
    if (alertAt != null) {
      // The alert is made right after the report, so allow a minute.
      query = query.lte('created_at',
          alertAt.add(const Duration(minutes: 1)).toUtc().toIso8601String());
    }
    final rows =
        await query.order('created_at', ascending: false).limit(1);
    if (rows.isEmpty) return null;
    final row = rows.first;

    String? photoUrl;
    final path = (row['photo_path'] ?? '').toString();
    if (path.isNotEmpty) {
      try {
        photoUrl = await supabase.storage
            .from('report-photos')
            .createSignedUrl(path, 600);
      } catch (e) {
        debugPrint('Report photo link failed: $e');
      }
    }

    // Who reported it.
    var who = 'Customer';
    final uid = row['reported_by']?.toString();
    if (uid != null && uid.isNotEmpty) {
      try {
        final u = await supabase
            .from('users')
            .select('username, full_name')
            .eq('id', uid)
            .maybeSingle();
        final name = '${u?['username'] ?? ''}'.trim();
        final full = '${u?['full_name'] ?? ''}'.trim();
        if (name.isNotEmpty) {
          who = name;
        } else if (full.isNotEmpty) {
          who = full;
        }
      } catch (e) {
        debugPrint('Report: reporter name skipped: $e');
      }
    }

    final v = row['vehicles'] as Map?;
    return CustomerReportDetails(
      vehicleId: (row['vehicle_id'] ?? '').toString(),
      vehicleTitle: v == null ? 'Vehicle' : _vehicleTitle(v),
      rentalId: rentalId,
      reportedBy: who,
      reportedAt: DateTime.parse(row['created_at'] as String).toLocal(),
      description: (row['issue_description'] ?? '').toString().trim(),
      hasPhoto: path.isNotEmpty,
      photoUrl: photoUrl,
      resolved: (row['status'] ?? '').toString() == 'resolved',
    );
  }

  static String _vehicleTitle(Map v) {
    final id = '${v['id']}';
    final type = '${v['type']}';
    final custom = '${v['display_name'] ?? ''}'.trim();
    if (custom.isNotEmpty) return custom;
    return id.toLowerCase().startsWith(type.toLowerCase()) ? id : '$type $id';
  }

  // ---------- O6 End rental ----------

  static Future<String> uploadIssuePhoto(
      String rentalId, Uint8List bytes) async {
    final uid = supabase.auth.currentUser!.id;
    final path = '$uid/$rentalId-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await supabase.storage.from('report-photos').uploadBinary(path, bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  // ---------- Handover check (ADP-231) ----------

  /// O5: adds what is wrong (and an optional photo) to the handover check
  /// that owner_start_rental just saved, for a "Minor issue".
  static Future<void> savePickupIssue(String rentalId,
      {required String notes, String? photoPath}) async {
    await supabase.rpc('owner_save_pickup_issue', params: {
      'p_rental_id': rentalId,
      'p_notes': notes,
      'p_photo_path': photoPath,
    });
  }

  /// O5 "Damaged": marks the booked vehicle under repair, so it leaves
  /// the walk-in list and the customer app, and shows as HIGH in O12.
  static Future<void> markRentalVehicleUnderRepair(String rentalId) async {
    final row = await supabase
        .from('rentals')
        .select('vehicle_id')
        .eq('id', rentalId)
        .single();
    await setVehicleUnderRepair(row['vehicle_id'].toString(), true);
  }

  /// O6: the condition saved at handover, so the owner can compare it with
  /// the return. The photo comes back as a 10-minute signed link.
  static Future<PickupCheck?> fetchPickupCheck(String rentalId) async {
    final rows = await supabase
        .from('vehicle_condition_checks')
        .select('condition, notes, photo_url, recorded_at')
        .eq('rental_id', rentalId)
        .eq('stage', 'pickup')
        .order('recorded_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final path = (row['photo_url'] ?? '').toString();
    String? photoUrl;
    if (path.isNotEmpty) {
      try {
        photoUrl = await supabase.storage
            .from('report-photos')
            .createSignedUrl(path, 600);
      } catch (e) {
        debugPrint('Handover photo link failed: $e');
      }
    }
    final notes = (row['notes'] ?? '').toString().trim();
    return PickupCheck(
      condition: (row['condition'] ?? 'Good').toString(),
      notes: notes.isEmpty ? null : notes,
      photoUrl: photoUrl,
    );
  }

  static Future<void> endRental(
    String rentalId, {
    required DateTime returnTime,
    required String condition,
    String? issueNote,
    String? issuePhotoPath,
    bool waive = false,
    String? method,
  }) async {
    await supabase.rpc('owner_end_rental', params: {
      'p_rental_id': rentalId,
      'p_return_time': returnTime.toUtc().toIso8601String(),
      'p_condition': condition,
      'p_issue_note': issueNote,
      'p_issue_photo': issuePhotoPath,
      'p_waive': waive,
      'p_payment_method': method,
    });
  }

  // ---------- IC photos ----------

  static Future<({Uint8List? front, Uint8List? back})> openIc(
      OwnerRental r) async {
    await supabase.from('ic_access_log').insert({
      'customer_id': r.customerId,
      'rental_id': r.id,
    });
    return (
      front: await downloadIc(r.icFrontPath),
      back: await downloadIc(r.icBackPath),
    );
  }

  static Future<Uint8List?> downloadIc(Object? path) async {
    if (path == null) return null;
    return supabase.storage.from('ic-documents').download(path as String);
  }
}

/// One C11 customer report, for the O8 report details screen (ADP-230).
class CustomerReportDetails {
  final String vehicleId;
  final String vehicleTitle;
  final String rentalId;
  final String reportedBy;
  final DateTime reportedAt;
  final String description;
  final bool hasPhoto; // a photo was attached
  final String? photoUrl; // null if there is no photo or the link failed
  final bool resolved; // the owner already logged a service for it

  const CustomerReportDetails({
    required this.vehicleId,
    required this.vehicleTitle,
    required this.rentalId,
    required this.reportedBy,
    required this.reportedAt,
    required this.description,
    required this.hasPhoto,
    required this.photoUrl,
    required this.resolved,
  });
}

/// The vehicle's condition at handover (O5), shown on O6 (ADP-231).
class PickupCheck {
  final String condition; // 'Good' | 'Minor issue'
  final String? notes;
  final String? photoUrl; // signed link, null if no photo

  const PickupCheck({required this.condition, this.notes, this.photoUrl});

  bool get isGood => condition == 'Good';
}
