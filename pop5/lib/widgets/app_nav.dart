import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Floating rounded bottom bar shared by C3, C12, C13 and C14.
/// 0 = Rent, 1 = My rentals, 2 = Notifications, 3 = Settings.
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

  static const _items = <(IconData, IconData, String)>[
    (Icons.pedal_bike_outlined, Icons.pedal_bike, 'Rent'),
    (Icons.receipt_long_outlined, Icons.receipt_long, 'My rentals'),
    (Icons.notifications_none_rounded, Icons.notifications_rounded, 'Alerts'),
    (Icons.settings_outlined, Icons.settings, 'Settings'),
  ];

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
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: _NavItem(
                  icon: currentIndex == i ? _items[i].$2 : _items[i].$1,
                  label: _items[i].$3,
                  selected: currentIndex == i,
                  badge: i == 2 ? unread : 0,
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