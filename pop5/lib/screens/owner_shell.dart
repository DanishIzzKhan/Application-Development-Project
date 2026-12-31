import '../widgets/auto_refresh.dart';
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/app_nav.dart';
import 'c1_login.dart';
import 'o3_rentals.dart';
import 'o2_home.dart';
import 'o7_live_map.dart';
import 'o8_alerts.dart';
import 'o9_vehicles.dart';
import 'o11_payments.dart';
import 'o12_ai_maintenance.dart';
import 'o14_reports.dart';
import 'o15_more.dart';
import 'o16_settings.dart';
import 'o17_customers.dart';

/// Owner app frame: shows one tab at a time with the bottom bar
/// (Home · Rentals · [Scan QR] · Map · Vehicles). More is opened from the
/// grid button on the Home screen.
///
/// Tabs: O2 Home, O3 Rentals, O7 Live map, O9 Vehicles, O15 More.
/// Log out (O15 More and O16 Settings) is handled here, so both behave the same.
class OwnerShell extends StatefulWidget {
  /// Which tab to open first: 0 = Home (default after login), 1 = Rentals.
  final int initialTab;
  const OwnerShell({super.key, this.initialTab = 0});

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell>
    with SingleTickerProviderStateMixin {
  late int _tab = widget.initialTab;

  // Lets the middle Scan button open the scanner that belongs to Rentals.
  final _rentalsKey = GlobalKey<RentalsScreenState>();

  // Short fade each time the tab changes (the tabs themselves stay alive).
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    ownerTab.value = _tab;
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _selectTab(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    ownerTab.value = i; // tells that tab to reload now
    _fade.forward(from: 0);
  }

  /// Middle QR button: go to Rentals, then open the booking scanner (O3b).
  void _scan() {
    _selectTab(1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rentalsKey.currentState?.openScan();
    });
  }

  // IndexedStack keeps every tab alive, so switching tabs and coming back
  // does not reset the Rentals list.

  /// Asks first, signs out of Supabase, then shows the login screen with
  /// every owner screen removed (Back can't return to the owner app).
  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Log out?', style: inter(18, weight: FontWeight.w700)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: inter(14, color: AppColors.text2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Log out', style: inter(14, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await Api.signOut();
    } catch (e) {
      debugPrint('Sign out failed: $e'); // still leave the owner app
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    void pushPage(Widget page) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    }

    final pages = <Widget>[
      O2HomeScreen(
        onOpenAlerts: () => pushPage(
          O8AlertsScreen(
            onOpenMap: () {
              Navigator.pop(context);
              _selectTab(2);
            },
          ),
        ),
        onOpenSettings: () => pushPage(O16SettingsScreen(onLogout: _logout)),
        onOpenReports: () => pushPage(const O14ReportsScreen()),
        onOpenMaintenance: () => pushPage(const O12AiMaintenanceScreen()),
        onOpenMore: () => _selectTab(4), // More is no longer in the bar
      ),
      RentalsScreen(key: _rentalsKey), // O3 Rentals
      const O7LiveMapScreen(), // O7 Live map
      const O9VehiclesScreen(), // O9 Vehicles
      O15MoreScreen(
        onOpenPayments: () => pushPage(const O11PaymentsScreen()),
        onOpenCustomers: () => pushPage(const O17CustomersScreen()),
        onOpenMaintenance: () => pushPage(const O12AiMaintenanceScreen()),
        onOpenAlerts: () => pushPage(
          O8AlertsScreen(
            onOpenMap: () {
              Navigator.pop(context);
              _selectTab(2);
            },
          ),
        ),
        onOpenReports: () => pushPage(const O14ReportsScreen()),
        onOpenSettings: () => pushPage(O16SettingsScreen(onLogout: _logout)),
        onLogout: _logout,
      ),
    ];

    return Scaffold(
      body: FadeTransition(
        opacity: CurvedAnimation(parent: _fade, curve: Curves.easeOut),
        child: IndexedStack(index: _tab, children: pages),
      ),
      bottomNavigationBar: SafeArea(
        child: OwnerNavBar(
          currentIndex: _tab,
          onSelect: _selectTab,
          onScan: _scan,
        ),
      ),
    );
  }
}
