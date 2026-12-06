import 'package:flutter/material.dart';

import '../theme.dart';

/// Bottom-bar icon with the unread badge on its top-right corner.
/// Replaces the old Positioned(top: 8, left: 53) badge, which sat in the
/// wrong place (touching the label) and moved with the screen width.
class NavIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final int badge;

  const NavIcon({
    super.key,
    required this.icon,
    required this.color,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: 22, color: color),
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
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badge > 9 ? '9+' : '$badge',
                style: inter(10, weight: FontWeight.w700, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}