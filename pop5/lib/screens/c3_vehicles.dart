import 'dart:async';
 
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../models/vehicle.dart';
import '../services/api.dart';
import '../services/customer_api.dart';
import '../services/location_reporter.dart';
import '../widgets/auto_refresh.dart';
import '../theme.dart';
import '../widgets/app_nav.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import '../widgets/vehicle_photo.dart';
import 'c4_filter_panel.dart';
import 'c5_book_vehicle.dart';
import 'c9_active_rental.dart';
import 'c9b_rental_ten_min_left.dart';
import 'c9c_rental_overdue.dart';
import 'c12_my_rentals.dart';
import 'c13_notifications.dart';
import 'c14_settings.dart';
import 'c9d_pay_late_charge.dart';
 
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});
 
  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}
 
class _VehiclesScreenState extends State<VehiclesScreen>
    with AutoRefresh<VehiclesScreen> {
  VehicleFilter _filter = const VehicleFilter();
  List<Vehicle> _vehicles = [];
  List<String> _types = const ['Bicycle', 'Scooter']; // from the fleet
  ({String id, String vehicle, DateTime end})? _active;
  int _unread = 0;
  List<PendingLateCharge> _lateDue = const []; // unpaid late charges
  bool _loading = true;
  String? _error;
  Timer? _ticker;
 
  @override
  void initState() {
    super.initState();
    _load();
    // keeps the "0:42 left" banner fresh
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _active != null) setState(() {});
    });
    startAutoRefresh();
  }
 
  @override
  Future<void> silentRefresh() => _load(silent: true);

  @override
  void dispose() {
    stopAutoRefresh();
    _ticker?.cancel();
    super.dispose();
  }
 
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        Api.fetchVehicles(_filter),
        Api.fetchActiveRental(),
        Api.fetchUnreadCount(),
        CustomerApi.fetchVehicleTypes(),
        CustomerApi.fetchPendingLateCharges(),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicles = results[0] as List<Vehicle>;
        _active = results[1] as ({String id, String vehicle, DateTime end})?;
        _unread = results[2] as int;
        _types = results[3] as List<String>;
        _lateDue = results[4] as List<PendingLateCharge>;
      });
      // keep sharing the location while a rental is running, wherever the
      // customer is in the app
      final running = results[1] as ({String id, String vehicle, DateTime end})?;
      if (running != null) {
        LocationReporter.ensureRunning(running.id);
      } else {
        LocationReporter.stopAll();
      }
    } on PostgrestException catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    } catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }
 
  Future<void> _openFilter() async {
    final result = await showFilterPanel(context, _filter, types: _types);
    if (result == null) return;
    _filter = result;
    _load();
  }
 
  Future<void> _book(Vehicle v) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BookVehicleScreen(vehicle: v)),
    );
    // C8 "Done" jumps straight back here, so always refresh on return.
    if (mounted) _load();
  }
 
  /// Banner tap: more than 10 min left -> C9, 10 min or less -> C9b,
  /// past the end time -> C9c.
  Future<void> _openActive() async {
    final a = _active;
    if (a == null) return;
    final left = a.end.difference(DateTime.now());
    final Widget screen = left.isNegative
        ? RentalOverdueScreen(bookingId: a.id)
        : left <= const Duration(minutes: 10)
            ? RentalTenMinLeftScreen(bookingId: a.id)
            : ActiveRentalScreen(bookingId: a.id);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }
 
  String _remaining(DateTime end) {
    final d = end.difference(DateTime.now());
    if (d.isNegative) return 'Overdue';
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    return '${d.inHours}:$m left';
  }
 
  /// Bottom bar: 1 = My rentals (C12), 2 = Notifications (C13), 3 = Settings (C14).
  void _openTab(int index) {
    final Widget dest = switch (index) {
      1 => const MyRentalsScreen(),
      2 => const NotificationsScreen(),
      _ => const SettingsScreen(),
    };
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => dest,
        transitionDuration: const Duration(milliseconds: 240),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }
 
  /// Same effect as choosing a type in the filter panel (C4).
  void _pickType(String? t) {
    if (_filter.type == t) return;
    _filter = t == null
        ? _filter.copyWith(clearType: true)
        : _filter.copyWith(type: t);
    _load();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  IconData _typeIcon(String? t) {
    final s = (t ?? '').toLowerCase();
    if (s.contains('scooter')) return Icons.electric_scooter;
    if (s.contains('bubble')) return Icons.bolt_rounded;
    if (t == null) return Icons.apps_rounded;
    return Icons.pedal_bike;
  }

  // ---- header: greeting, bell, availability ----
  Widget _header(int availableCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 62),
      decoration: const BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_greeting(),
                          style: inter(14,
                              weight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.8))),
                      const SizedBox(height: 2),
                      Text('Ready to ride?',
                          style: inter(26,
                              weight: FontWeight.w800, color: Colors.white)),
                    ],
                  ),
                ),
                Pressable(
                  onTap: () => _openTab(2),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.notifications_none_rounded,
                            color: Colors.white, size: 24),
                      ),
                      if (_unread > 0)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 18),
                            height: 18,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: Text(_unread > 9 ? '9+' : '$_unread',
                                style: inter(9,
                                    weight: FontWeight.w800,
                                    color: Colors.white)),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: Color(0xFF7BE0A5), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text('$availableCount available now',
                      style: inter(12,
                          weight: FontWeight.w700, color: Colors.white)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- ride-type tiles (tap = same as picking a type in the filter) ----
  Widget _typeTiles() {
    const fg = [AppColors.teal, AppColors.blue, AppColors.amber, AppColors.violet];
    const bg = [
      AppColors.tealSoft,
      AppColors.blueSoft,
      AppColors.amberSoft,
      AppColors.violetSoft
    ];
    final entries = <String?>[null, ..._types.take(3)];
    return Container(
      height: 112,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppColors.softShadow,
      ),
      child: Row(
        children: [
          for (var i = 0; i < entries.length; i++)
            Expanded(
              child: Pressable(
                onTap: () => _pickType(entries[i]),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: bg[i % 4],
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _filter.type == entries[i]
                              ? fg[i % 4]
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Icon(_typeIcon(entries[i]),
                          color: fg[i % 4], size: 27),
                    ),
                    const SizedBox(height: 8),
                    Text(entries[i] ?? 'All',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(11.5, weight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _promo() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.teal, AppColors.blue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Grace time on every ride',
                    style: inter(16,
                        weight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 4),
                Text(
                    'Return within the grace period after your slot ends and pay no late charge.',
                    style: inter(12,
                        weight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.9),
                        )),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.schedule_rounded,
                color: Colors.white, size: 26),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final availableCount = _vehicles.where((v) => v.isAvailable).length;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              color: AppColors.teal,
              edgeOffset: 80,
              child: ListView(
                physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics()),
                padding: EdgeInsets.zero,
                children: [
                  // header with the ride-type card overlapping its bottom edge
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Column(
                        children: [
                          _header(availableCount),
                          const SizedBox(height: 112 - 34),
                        ],
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 0,
                        height: 112,
                        child: _typeTiles(),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final c in _lateDue) ...[
                          FadeSlideIn(child: _lateBanner(c)),
                          const SizedBox(height: 14),
                        ],
                        _promo(),
                        const SizedBox(height: 20),
                        if (_active != null) ...[
                          FadeSlideIn(child: _activeBanner()),
                          const SizedBox(height: 20),
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$availableCount available now',
                                    style:
                                        inter(18, weight: FontWeight.w800)),
                                const SizedBox(height: 2),
                                Text('Pick a ride and go',
                                    style:
                                        inter(12.5, color: AppColors.text2)),
                              ],
                            ),
                            Pressable(
                              onTap: _openFilter,
                              child: Container(
                                height: 42,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: AppColors.softShadow,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.tune_rounded,
                                        size: 18, color: AppColors.teal),
                                    const SizedBox(width: 6),
                                    Text(_filter.typeLabel,
                                        style: inter(13.5,
                                            weight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.only(top: 40),
                            child: BikeLoading(label: 'Finding rides…'),
                          )
                        else if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: Column(
                              children: [
                                Text('Could not load vehicles.\n$_error',
                                    textAlign: TextAlign.center,
                                    style:
                                        inter(14, color: AppColors.text2)),
                                TextButton(
                                    onPressed: _load,
                                    child: const Text('Try again')),
                              ],
                            ),
                          )
                        else if (_vehicles.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 40),
                            child: Text('No vehicles match your filter.',
                                textAlign: TextAlign.center,
                                style: inter(14, color: AppColors.text2)),
                          )
                        else
                          for (var i = 0; i < _vehicles.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: FadeSlideIn(
                                index: i,
                                child: _VehicleCard(
                                  vehicle: _vehicles[i],
                                  onBook: () => _book(_vehicles[i]),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: CustomerNavBar(
                currentIndex: 0, onSelect: _openTab, unread: _unread),
          ),
        ],
      ),
    );
  }

  /// "Rental in progress" banner (tap = open the rental).
  /// Unpaid late charge added by the owner ("Pay later").
  Widget _lateBanner(PendingLateCharge c) {
    return Pressable(
      onTap: () async {
        final paid = await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => PayLateChargeScreen(
                paymentId: c.paymentId, vehicle: c.vehicle, amount: c.amount)));
        if (paid == true) _load();
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.amberSoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: AppColors.amber, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Late charge to pay',
                      style: inter(14, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${c.vehicle} · pay to book again',
                      overflow: TextOverflow.ellipsis,
                      style: inter(12, color: AppColors.text2)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.amber,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text('Pay RM ${c.amount.toStringAsFixed(2)}',
                  style: inter(12.5,
                      weight: FontWeight.w800, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activeBanner() {
    return Pressable(
      onTap: _openActive,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: AppColors.teal.withValues(alpha: 0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(14),
              ),
              child:
                  const Icon(Icons.pedal_bike, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Rental in progress',
                      style: inter(12,
                          weight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.8))),
                  const SizedBox(height: 2),
                  Text(_active!.vehicle,
                      overflow: TextOverflow.ellipsis,
                      style: inter(15,
                          weight: FontWeight.w800, color: Colors.white)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(_remaining(_active!.end),
                  style: inter(12.5,
                      weight: FontWeight.w800, color: AppColors.teal)),
            ),
          ],
        ),
      ),
    );
  }
}

/// One vehicle row: photo, name, price, status, Book.
class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;
  final VoidCallback onBook;
  const _VehicleCard({required this.vehicle, required this.onBook});

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final maint = v.statusLabel.toLowerCase().contains('maint');
    final statusColor = v.isAvailable
        ? AppColors.green
        : maint
            ? AppColors.amber
            : AppColors.orange;
    final statusBg = v.isAvailable
        ? AppColors.greenSoft
        : maint
            ? AppColors.amberSoft
            : AppColors.orangeSoft;
    return Pressable(
      onTap: v.isAvailable ? onBook : null,
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: AppColors.softShadow,
        ),
        child: Row(
          children: [
            VehiclePhoto(vehicle: v, width: 88, height: 88, radius: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(15, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(v.typeLabel,
                      style: inter(12,
                          weight: FontWeight.w500, color: AppColors.text2)),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(v.priceLabel,
                          style: inter(16,
                              weight: FontWeight.w800, color: AppColors.teal)),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text('/ 20 min',
                            style: inter(11.5,
                                weight: FontWeight.w500,
                                color: AppColors.hint)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(v.statusLabel,
                      style: inter(10.5,
                          weight: FontWeight.w700, color: statusColor)),
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    gradient: v.isAvailable ? AppColors.buttonGradient : null,
                    color: v.isAvailable ? null : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(v.isAvailable ? 'Book' : 'Unavailable',
                      style: inter(12.5,
                          weight: FontWeight.w700,
                          color:
                              v.isAvailable ? Colors.white : AppColors.hint)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
