import '../widgets/auto_refresh.dart';
import '../widgets/bike_loader.dart';
import '../widgets/friendly_error.dart';
import 'package:flutter/material.dart';
import '../models/vehicle.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/vehicle_photo.dart';
import 'o10_add_vehicle.dart';

/// O9 Vehicles Management Screen (Connected to Supabase)
class O9VehiclesScreen extends StatefulWidget {
  const O9VehiclesScreen({super.key});

  @override
  State<O9VehiclesScreen> createState() => _O9VehiclesScreenState();
}

class _O9VehiclesScreenState extends State<O9VehiclesScreen>
    with AutoRefresh<O9VehiclesScreen> {
  String _selectedCategory = 'All';
  List<Vehicle> _vehicles = [];
  bool _loading = true;
  String? _error;

  final List<String> _categories = [
    'All',
    'Bicycles',
    'Scooters',
    'Pushbike',
    'Bubble Stick',
  ];

  @override
  void initState() {
    super.initState();
    _loadVehicles();
    startAutoRefresh();
  }

  @override
  void dispose() {
    stopAutoRefresh();
    super.dispose();
  }

  @override
  int? get ownerTabIndex => 3;

  @override
  Future<void> silentRefresh() => _loadVehicles(silent: true);

  Future<void> _loadVehicles({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await Api.fetchOwnerVehicles();
      if (mounted) {
        setState(() {
          _vehicles = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (silent) return;
      if (mounted) {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
        });
      }
    }
  }

  bool _matchesCategory(Vehicle v) {
    switch (_selectedCategory) {
      case 'Bicycles':
        return v.type == 'Bicycle';
      case 'Scooters':
        return v.type == 'Scooter';
      case 'Pushbike':
        return v.type == 'Pushbike';
      case 'Bubble Stick':
        return v.type == 'Bubble Stick';
      default:
        return true;
    }
  }

  String _badgeText(String status) {
    switch (status) {
      case 'Rented':
        return 'ON RENTAL';
      case 'Maintenance':
        return 'UNDER REPAIR';
      case 'Not in use':
        return 'NOT IN USE';
      default:
        return 'AVAILABLE';
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'Scooter':
        return Icons.electric_scooter;
      case 'Bubble Stick':
        return Icons.auto_awesome;
      default:
        return Icons.pedal_bike;
    }
  }

  Future<void> _openAddVehicle() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const O10AddVehicleScreen()),
    );
    if (changed == true && mounted) {
      await _loadVehicles();
    }
  }

  Future<void> _openEditVehicle(Vehicle vehicle) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => O10AddVehicleScreen(vehicle: vehicle),
      ),
    );
    if (changed == true && mounted) {
      await _loadVehicles();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredVehicles = _vehicles.where(_matchesCategory).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _header(),
          Expanded(
            child: RefreshIndicator(
        onRefresh: _loadVehicles,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Row(
                  children: _categories.map((cat) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: _buildFilterChip(cat),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: BikeLoading(),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      Text(
                        'Failed to load vehicles:\n$_error',
                        textAlign: TextAlign.center,
                        style: inter(13, color: Colors.red),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _loadVehicles,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (filteredVehicles.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      'No vehicles in this category',
                      style: inter(14, color: AppColors.hint),
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    children: [
                      for (final item in filteredVehicles)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: GestureDetector(
                            onTap: () => _openEditVehicle(item),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppColors.border),
                                boxShadow: AppColors.softShadow,
                              ),
                              child: Row(
                                children: [
                                  VehiclePhoto(
                                      vehicle: item,
                                      width: 60,
                                      height: 60,
                                      radius: 14),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item.name,
                                            style: inter(15,
                                                weight: FontWeight.w700,
                                                color: AppColors.ink)),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${item.type} • ${item.priceLabel} / 20 min • Late: ${item.latePriceLabel}',
                                          style: inter(12, color: AppColors.text2),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildWireframeBadge(_badgeText(item.status)),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    Widget round(IconData icon, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.ink, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Vehicles',
                        style: inter(26, weight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text('${_vehicles.length} in your fleet',
                        style: inter(13,
                            weight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.8))),
                  ],
                ),
              ),
              round(Icons.refresh_rounded, _loadVehicles),
              const SizedBox(width: 8),
              round(Icons.add_rounded, _openAddVehicle),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _selectedCategory == label;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.dark : AppColors.surface,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: isSelected ? AppColors.dark : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: inter(
            13,
            weight: isSelected ? FontWeight.w600 : FontWeight.w400,
            color: isSelected ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }

  Widget _buildWireframeBadge(String status) {
    Color fg;
    Color bg;
    switch (status) {
      case 'ON RENTAL':
        fg = AppColors.blue;
        bg = AppColors.blueSoft;
        break;
      case 'UNDER REPAIR':
        fg = AppColors.amber;
        bg = AppColors.amberSoft;
        break;
      case 'NOT IN USE':
        fg = AppColors.text2;
        bg = AppColors.divider;
        break;
      default:
        fg = AppColors.green;
        bg = AppColors.greenSoft;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        status,
        style: inter(10, weight: FontWeight.w800, color: fg),
      ),
    );
  }
}
