import 'dart:async';
 
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../models/vehicle.dart';
import '../services/api.dart';
import '../services/customer_api.dart';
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
 
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});
 
  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}
 
class _VehiclesScreenState extends State<VehiclesScreen> {
  VehicleFilter _filter = const VehicleFilter();
  List<Vehicle> _vehicles = [];
  List<String> _types = const ['Bicycle', 'Scooter']; // from the fleet
  ({String id, String vehicle, DateTime end})? _active;
  int _unread = 0;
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
  }
 
  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
 
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        Api.fetchVehicles(_filter),
        Api.fetchActiveRental(),
        Api.fetchUnreadCount(),
        CustomerApi.fetchVehicleTypes(),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicles = results[0] as List<Vehicle>;
        _active = results[1] as ({String id, String vehicle, DateTime end})?;
        _unread = results[2] as int;
        _types = results[3] as List<String>;
      });
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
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
 
  @override
  Widget build(BuildContext context) {
    final availableCount = _vehicles.where((v) => v.isAvailable).length;
 
    return Scaffold(
      appBar: const AppHeader(title: 'Rent a vehicle', showBack: false),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                color: AppColors.teal,
                child: ListView(
                  physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics()),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    if (_active != null) ...[
                      FadeSlideIn(
                        child: Pressable(
                          onTap: _openActive,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: AppColors.heroGradient,
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      AppColors.teal.withValues(alpha: 0.35),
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
                                    color:
                                        Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.pedal_bike,
                                      color: Colors.white, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Rental in progress',
                                          style: inter(12,
                                              weight: FontWeight.w600,
                                              color: Colors.white
                                                  .withValues(alpha: 0.8))),
                                      const SizedBox(height: 2),
                                      Text(_active!.vehicle,
                                          overflow: TextOverflow.ellipsis,
                                          style: inter(15,
                                              weight: FontWeight.w800,
                                              color: Colors.white)),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(_remaining(_active!.end),
                                      style: inter(12.5,
                                          weight: FontWeight.w800,
                                          color: AppColors.teal)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$availableCount available now',
                                style: inter(16, weight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text('Pick a ride and go',
                                style: inter(12.5, color: AppColors.text2)),
                          ],
                        ),
                        Pressable(
                          onTap: _openFilter,
                          child: Container(
                            height: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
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
                    const SizedBox(height: 16),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(top: 56),
                        child: BikeLoading(label: 'Finding rides…'),
                      )
                    else if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: Column(
                          children: [
                            Text('Could not load vehicles.\n$_error',
                                textAlign: TextAlign.center,
                                style: inter(14, color: AppColors.text2)),
                            TextButton(
                                onPressed: _load, child: const Text('Try again')),
                          ],
                        ),
                      )
                    else if (_vehicles.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 48),
                        child: Text('No vehicles match your filter.',
                            textAlign: TextAlign.center,
                            style: inter(14, color: AppColors.text2)),
                      )
                    else
                      _VehicleGrid(vehicles: _vehicles, onBook: _book),
                  ],
                ),
              ),
            ),
            CustomerNavBar(currentIndex: 0, onSelect: _openTab, unread: _unread),
          ],
        ),
      ),
    );
  }
}
 
/// 2-column grid of vehicle cards (photo on top, details, Book button).
class _VehicleGrid extends StatelessWidget {
  final List<Vehicle> vehicles;
  final void Function(Vehicle) onBook;
  const _VehicleGrid({required this.vehicles, required this.onBook});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: vehicles.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        mainAxisExtent: 282,
      ),
      itemBuilder: (_, i) => FadeSlideIn(
        index: i,
        child: _VehicleCard(
            vehicle: vehicles[i], onBook: () => onBook(vehicles[i])),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;
  final VoidCallback onBook;
  const _VehicleCard({required this.vehicle, required this.onBook});

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final isScooter = v.typeLabel.toLowerCase().contains('scooter');
    final statusColor = v.isAvailable
        ? AppColors.green
        : v.statusLabel.toLowerCase().contains('maint')
            ? AppColors.amber
            : AppColors.orange;
    final statusBg = v.isAvailable
        ? AppColors.greenSoft
        : v.statusLabel.toLowerCase().contains('maint')
            ? AppColors.amberSoft
            : AppColors.orangeSoft;
    return Pressable(
      onTap: v.isAvailable ? onBook : null,
      scale: 0.97,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: AppColors.softShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                VehiclePhoto(vehicle: v, height: 118, radius: 0),
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isScooter
                          ? AppColors.violetSoft
                          : AppColors.blueSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(v.typeLabel,
                        style: inter(10.5,
                            weight: FontWeight.w800,
                            color: isScooter
                                ? AppColors.violet
                                : AppColors.blue)),
                  ),
                ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(15, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${v.priceLabel} / 20 min',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(12,
                            weight: FontWeight.w600, color: AppColors.text2)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(v.statusLabel,
                          style: inter(11,
                              weight: FontWeight.w700, color: statusColor)),
                    ),
                    const Spacer(),
                    Container(
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient:
                            v.isAvailable ? AppColors.buttonGradient : null,
                        color: v.isAvailable ? null : AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text('Book',
                          style: inter(14,
                              weight: FontWeight.w700,
                              color: v.isAvailable
                                  ? Colors.white
                                  : AppColors.hint)),
                    ),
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