import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auto_refresh.dart';
import '../theme.dart';
import '../widgets/app_nav.dart';
import '../widgets/friendly_error.dart';
import '../widgets/common.dart';
import 'c3_vehicles.dart';
import 'c8_receipt.dart';
import 'c9_active_rental.dart';
import 'c12_my_rentals.dart';
import 'c14_settings.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with AutoRefresh<NotificationsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
    startAutoRefresh();
  }

  @override
  void dispose() {
    stopAutoRefresh();
    super.dispose();
  }

  @override
  Future<void> silentRefresh() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) throw Exception('Not logged in');

      final res = await Supabase.instance.client
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _items = [
          for (final e in res) Map<String, dynamic>.from(e),
        ];
      });
    } on PostgrestException catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    } catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await Supabase.instance.client
          .from('notifications')
          .update({'read_at': now})
          .eq('user_id', userId)
          .isFilter('read_at', null);

      if (!mounted) return;
      setState(() {
        for (final n in _items) {
          n['read_at'] ??= now;
        }
      });
      showToast(context, 'All notifications marked as read.');
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e, 'Failed to update notifications'));
    }
  }

  Future<void> _onTapItem(Map<String, dynamic> item) async {
    final id = item['id'];
    if (item['read_at'] == null && id != null) {
      final now = DateTime.now().toUtc().toIso8601String();
      setState(() => item['read_at'] = now);
      try {
        await Supabase.instance.client
            .from('notifications')
            .update({'read_at': now}).eq('id', id);
      } catch (_) {}
    }

    final type = (item['type'] ?? '').toString();
    final rentalId = item['rental_id']?.toString();
    if (!mounted || rentalId == null || rentalId.isEmpty) return;

    if (type == 'receipt' || type == 'payment' || type == 'late_charge') {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ReceiptScreen(bookingId: rentalId)),
      );
    } else {
      // overdue, boundary_warning, out_of_park, lost_signal, reminders
      Navigator.of(context).push(
        MaterialPageRoute(
            builder: (_) => ActiveRentalScreen(bookingId: rentalId)),
      );
    }
  }

  IconData _iconFor(Map<String, dynamic> item) {
    final type = (item['type'] ?? '').toString().toLowerCase();
    final title = (item['title'] ?? '').toString().toLowerCase();

    if (type.contains('payment') || title.contains('payment')) {
      return Icons.check_circle_outline;
    }
    if (type.contains('reminder') ||
        type.contains('timer') ||
        type.contains('overdue') ||
        type.contains('late') ||
        title.contains('minutes')) {
      return Icons.timer_outlined;
    }
    if (type.contains('boundary') ||
        type.contains('out_of_park') ||
        type.contains('lost_signal') ||
        type.contains('geofence') ||
        title.contains('boundary')) {
      return Icons.location_on_outlined;
    }
    if (type.contains('receipt') || title.contains('receipt')) {
      return Icons.receipt_long_outlined;
    }
    if (type.contains('identity') ||
        type == 'ic' ||
        type.startsWith('ic_') ||
        title.contains('verified')) {
      return Icons.shield_outlined;
    }
    return Icons.notifications_none;
  }

  String _timeAgo(String? iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  void _switchTab(int index) {
    if (index == 2) return;
    final Widget dest = switch (index) {
      0 => const VehiclesScreen(),
      1 => const MyRentalsScreen(),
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

  /// Accent colours per notification kind: (icon colour, soft background).
  (Color, Color) _tintFor(Map<String, dynamic> item) {
    final type = (item['type'] ?? '').toString().toLowerCase();
    final title = (item['title'] ?? '').toString().toLowerCase();

    if (type.contains('overdue') ||
        type.contains('late') ||
        type.contains('boundary') ||
        type.contains('out_of_park') ||
        type.contains('lost_signal') ||
        type.contains('geofence')) {
      return (AppColors.red, AppColors.redSoft);
    }
    if (type.contains('payment') ||
        title.contains('payment') ||
        type.contains('receipt') ||
        title.contains('receipt')) {
      return (AppColors.green, AppColors.greenSoft);
    }
    if (type.contains('reminder') ||
        type.contains('timer') ||
        title.contains('minutes')) {
      return (AppColors.amber, AppColors.amberSoft);
    }
    if (type.contains('booking') || type.contains('rental')) {
      return (AppColors.blue, AppColors.blueSoft);
    }
    return (AppColors.teal, AppColors.tealSoft);
  }

  String _dayLabel(String? iso) {
    final dt = DateTime.tryParse(iso ?? '')?.toLocal();
    if (dt == null) return 'Earlier';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return 'Earlier';
  }

  Widget _header(int unreadCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
      color: AppColors.bg,
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Notifications',
                      style: inter(24, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    unreadCount > 0
                        ? '$unreadCount unread'
                        : 'You\'re all caught up',
                    style: inter(13,
                        weight: FontWeight.w500, color: AppColors.text2),
                  ),
                ],
              ),
            ),
            if (unreadCount > 0)
              Pressable(
                onTap: _markAllRead,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.tealSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.done_all_rounded,
                          size: 16, color: AppColors.teal),
                      const SizedBox(width: 6),
                      Text('Mark all read',
                          style: inter(12.5,
                              weight: FontWeight.w700,
                              color: AppColors.teal)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: inter(11.5, weight: FontWeight.w700, color: AppColors.hint)
            .copyWith(letterSpacing: 0.8),
      ),
    );
  }

  Widget _card(Map<String, dynamic> item) {
    final unread = item['read_at'] == null;
    final (fg, bg) = _tintFor(item);
    final title = (item['title'] ?? '').toString();
    final body = (item['body'] ?? item['message'] ?? '').toString();

    return Pressable(
      onTap: () => _onTapItem(item),
      child: Container(
        decoration: BoxDecoration(
          color: unread ? Colors.white : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(18),
          boxShadow: unread ? AppColors.softShadow : null,
          border: Border.all(
            color: unread ? AppColors.tealSoft : AppColors.divider,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                color: unread ? AppColors.teal : Colors.transparent,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 14, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(
                        icon: _iconFor(item),
                        color: unread ? fg : fg.withValues(alpha: 0.6),
                        background: bg,
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: inter(
                                      14.5,
                                      weight: unread
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: unread
                                          ? AppColors.ink
                                          : AppColors.text2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    _timeAgo(item['created_at']?.toString()),
                                    style: inter(11.5,
                                        weight: FontWeight.w500,
                                        color: AppColors.hint),
                                  ),
                                ),
                              ],
                            ),
                            if (body.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                body,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: inter(13,
                                        weight: FontWeight.w500,
                                        color: AppColors.text2)
                                    .copyWith(height: 1.4),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (unread) ...[
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: AppColors.teal,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _centerMessage({
    required IconData icon,
    required Color color,
    required Color background,
    required String title,
    required String text,
    Widget? action,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(32, 80, 32, 32),
      children: [
        Center(
          child: FadeSlideIn(
            child: Column(
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: background,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 40, color: color),
                ),
                const SizedBox(height: 20),
                Text(title,
                    textAlign: TextAlign.center,
                    style: inter(18, weight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(text,
                    textAlign: TextAlign.center,
                    style: inter(13.5,
                            weight: FontWeight.w500, color: AppColors.text2)
                        .copyWith(height: 1.45)),
                if (action != null) ...[
                  const SizedBox(height: 22),
                  action,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _content() {
    if (_loading && _items.isEmpty) return const BikeLoading();

    if (_error != null) {
      return _centerMessage(
        icon: Icons.cloud_off_rounded,
        color: AppColors.red,
        background: AppColors.redSoft,
        title: 'Couldn\'t load notifications',
        text: _error!,
        action: Pressable(
          onTap: _load,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
            decoration: BoxDecoration(
              gradient: AppColors.buttonGradient,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Text('Try again',
                style: inter(14, weight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return _centerMessage(
        icon: Icons.notifications_none_rounded,
        color: AppColors.teal,
        background: AppColors.tealSoft,
        title: 'You\'re all caught up',
        text:
            'Booking updates, payment receipts and ride reminders will show up here.',
      );
    }

    // Build a flat list of section labels + cards (items are newest first).
    final rows = <Widget>[];
    String? lastLabel;
    var n = 0;
    for (final item in _items) {
      final label = _dayLabel(item['created_at']?.toString());
      if (label != lastLabel) {
        rows.add(_sectionLabel(label));
        lastLabel = label;
      }
      rows.add(FadeSlideIn(
        index: n++,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _card(item),
        ),
      ));
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: rows,
    );
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _items.where((n) => n['read_at'] == null).length;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _header(unreadCount),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.teal,
              onRefresh: _load,
              child: _content(),
            ),
          ),
          SafeArea(
            top: false,
            child: CustomerNavBar(
              currentIndex: 2,
              unread: unreadCount,
              onSelect: _switchTab,
            ),
          ),
        ],
      ),
    );
  }
}
