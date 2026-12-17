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
