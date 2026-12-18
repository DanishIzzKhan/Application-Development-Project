import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// One tab of a [FloatingNavBar].
class NavSpec {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const NavSpec(this.icon, this.activeIcon, this.label);
}

/// Floating rounded bottom bar shared by the customer and owner apps.
class FloatingNavBar extends StatelessWidget {
  final List<NavSpec> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  /// Unread-style badge counts keyed by tab index.
  final Map<int, int> badges;

  const FloatingNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    this.badges = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Container(
        height: 68,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B2A33).withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: _NavItem(
                  icon: currentIndex == i ? items[i].activeIcon : items[i].icon,
                  label: items[i].label,
                  selected: currentIndex == i,
                  badge: badges[i] ?? 0,
                  onTap: () {
                    if (currentIndex == i) return;
                    HapticFeedback.selectionClick();
                    onSelect(i);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Customer bar: 0 = Rent, 1 = My rentals, 2 = Notifications, 3 = Settings.
class CustomerNavBar extends StatelessWidget {
  final int currentIndex;
  final int unread;
  final ValueChanged<int> onSelect;

  const CustomerNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    this.unread = 0,
  });

  static const _items = <NavSpec>[
    NavSpec(Icons.pedal_bike_outlined, Icons.pedal_bike, 'Rent'),
    NavSpec(Icons.receipt_long_outlined, Icons.receipt_long, 'My rentals'),
    NavSpec(Icons.notifications_none_rounded, Icons.notifications_rounded,
        'Alerts'),
    NavSpec(Icons.settings_outlined, Icons.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return FloatingNavBar(
      items: _items,
      currentIndex: currentIndex,
      onSelect: onSelect,
      badges: {2: unread},
    );
  }
}

/// Owner bar (Grab style): Home · Rentals · [raised Scan QR] · Map · Vehicles.
///
/// [currentIndex] uses the owner shell's tab numbers:
///   0 Home, 1 Rentals, 2 Map, 3 Vehicles (4 = More: no tab is highlighted).
/// The round QR button in the middle calls [onScan].
class OwnerNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  const OwnerNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onScan,
  });

  static const _left = <(int, NavSpec)>[
    (0, NavSpec(Icons.home_outlined, Icons.home_rounded, 'Home')),
    (1, NavSpec(Icons.assignment_outlined, Icons.assignment, 'Rentals')),
  ];
  static const _right = <(int, NavSpec)>[
    (2, NavSpec(Icons.location_on_outlined, Icons.location_on, 'Map')),
    (3, NavSpec(Icons.pedal_bike_outlined, Icons.pedal_bike, 'Vehicles')),
  ];

  Widget _tab((int, NavSpec) t) {
    final selected = currentIndex == t.$1;
    return Expanded(
      child: _NavItem(
        icon: selected ? t.$2.activeIcon : t.$2.icon,
        label: t.$2.label,
        selected: selected,
        badge: 0,
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          onSelect(t.$1);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The bar is 68 high; the QR button rises 20px above it. The whole
    // widget is 100 high so the raised part can still be tapped.
    return SizedBox(
      height: 100,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            height: 68,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0B2A33).withValues(alpha: 0.12),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  for (final t in _left) _tab(t),
                  // Space under the round button, with its label.
                  SizedBox(
                    width: 78,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('Scan',
                            style: inter(10.5,
                                weight: FontWeight.w800,
                                color: AppColors.teal)),
                      ),
                    ),
                  ),
                  for (final t in _right) _tab(t),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(child: _ScanButton(onTap: onScan)),
          ),
        ],
      ),
    );
  }
}

/// Round gradient QR button with a ring that matches the page background,
/// so it looks cut into the bar.
class _ScanButton extends StatefulWidget {
  final VoidCallback onTap;
  const _ScanButton({required this.onTap});

  @override
  State<_ScanButton> createState() => _ScanButtonState();
}

class _ScanButtonState extends State<_ScanButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: () {
        HapticFeedback.mediumImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.buttonGradient,
            border: Border.all(color: AppColors.bg, width: 5),
            boxShadow: [
              BoxShadow(
                color: AppColors.teal.withValues(alpha: 0.38),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(Icons.qr_code_scanner_rounded,
              color: Colors.white, size: 28),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : AppColors.hint;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: selected ? AppColors.buttonGradient : null,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedScale(
                  scale: selected ? 1.1 : 1,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  child: Icon(icon, size: 22, color: color),
                ),
                if (badge > 0)
                  Positioned(
                    right: -9,
                    top: -6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16),
                      height: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.red,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(badge > 9 ? '9+' : '$badge',
                          style: inter(9,
                              weight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(label,
                maxLines: 1,
                style: inter(10.5,
                    weight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: color)),
          ],
        ),
      ),
    );
  }
}


