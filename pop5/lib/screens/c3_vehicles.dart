import 'dart:async';
 
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../models/vehicle.dart';
import '../services/api.dart';
import '../services/customer_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/nav_icon.dart';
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
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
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
        transitionDuration: Duration.zero,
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
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_active != null) ...[
                      GestureDetector(
                        onTap: _openActive,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.ink,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'Rental in progress · ${_active!.vehicle}',
                                  overflow: TextOverflow.ellipsis,
                                  style: inter(14,
                                      weight: FontWeight.w600,
                                      color: Colors.white),
                                ),
                              ),
                              Text('${_remaining(_active!.end)} ›',
                                  style: inter(14,
                                      weight: FontWeight.w700,
                                      color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('$availableCount available now',
                            style: inter(14, color: AppColors.text2)),
                        GestureDetector(
                          onTap: _openFilter,
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: AppColors.dark, width: 1.5),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.filter_alt_outlined, size: 18),
                                const SizedBox(width: 6),
                                Text(_filter.typeLabel,
                                    style: inter(14, weight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: Center(child: CircularProgressIndicator()),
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
            _BottomNav(onSelect: _openTab, unread: _unread),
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
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 268,
      ),
      itemBuilder: (_, i) =>
          _VehicleCard(vehicle: vehicles[i], onBook: () => onBook(vehicles[i])),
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
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VehiclePhoto(vehicle: v, height: 110, radius: 0),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(15, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text('${v.typeLabel} · ${v.priceLabel} / 20 min',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: inter(12, color: AppColors.text2)),
                  const SizedBox(height: 4),
                  Text(v.statusLabel,
                      style: inter(12,
                          weight: FontWeight.w600, color: AppColors.dark)),
                  const Spacer(),
                  SizedBox(
                    height: 38,
                    child: FilledButton(
                      onPressed: v.isAvailable ? onBook : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.dark,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('Book',
                          style: inter(14,
                              weight: FontWeight.w600, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final ValueChanged<int> onSelect;
  final int unread;
  const _BottomNav({required this.onSelect, required this.unread});
 
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.divider, width: 1.5)),
      ),
      child: Row(
        children: [
          _item(Icons.pedal_bike, 'Rent', true, null),
          _item(Icons.receipt_long_outlined, 'My rentals', false,
              () => onSelect(1)),
          _item(Icons.notifications_none, 'Notifications', false,
              () => onSelect(2),
              badge: unread),
          _item(Icons.settings_outlined, 'Settings', false,
              () => onSelect(3)),
        ],
      ),
    );
  }
 
  Widget _item(IconData icon, String label, bool current, VoidCallback? onTap,
      {int badge = 0}) {
    final color = current ? AppColors.ink : AppColors.hint;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                NavIcon(icon: icon, color: color, badge: badge),
                const SizedBox(height: 3),
                Text(label,
                    style: inter(11,
                        weight: current ? FontWeight.w700 : FontWeight.w400,
                        color: color)),
              ],
            ),
            
          ],
        ),
      ),
    );
  }
}