import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/auto_refresh.dart';
import '../widgets/bike_loader.dart';
import '../widgets/friendly_error.dart';
import 'o7_live_map.dart';
import 'o7b_route_history.dart';
import 'o8b_report_details.dart';

enum _AlertFilter { all, unread, geofence, gps, overdue, payments }

enum _AlertCategory {
  geofenceExit,
  geofenceWarn,
  geofenceReturn,
  gpsLost,
  overdue,
  payment,
  maintenance,
  other,
}

class _AlertMeta {
  final _AlertCategory category;
  final Color color;
  final IconData icon;
  final String? badge;
  final bool isUrgent;
  final bool isMapAlert;

  const _AlertMeta({
    required this.category,
    required this.color,
    required this.icon,
    this.badge,
    this.isUrgent = false,
    this.isMapAlert = false,
  });
}

class O8AlertsScreen extends StatefulWidget {
  final VoidCallback? onOpenMap;

  const O8AlertsScreen({super.key, this.onOpenMap});

  @override
  State<O8AlertsScreen> createState() => _O8AlertsScreenState();
}

class _O8AlertsScreenState extends State<O8AlertsScreen>
    with AutoRefresh<O8AlertsScreen> {
  static const Color _dark = AppColors.ink;
  static const Color _muted = AppColors.text2;
  static const Color _border = AppColors.divider;
  static const Color _successGreen = Color(0xFF1E7E34);
  static const Color _red = Color(0xFFDC2626);
  static const Color _amber = Color(0xFFD97706);
  static const Color _orange = Color(0xFFEA580C);
  static const Color _blue = Color(0xFF2563EB);

  RealtimeChannel? _notifChannel;
  Timer? _reloadDebounce;
  Timer? _undoBarTimer;

  List<dynamic> _alerts = [];
  _AlertFilter _filter = _AlertFilter.all;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  ScaffoldMessengerState? _messenger;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
    _subscribeRealtimeAlerts();
    startAutoRefresh();
  }

  @override
  Future<void> silentRefresh() => _loadAlerts(silent: true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    stopAutoRefresh();
    _reloadDebounce?.cancel();
    _undoBarTimer?.cancel();
    if (_notifChannel != null) {
      supabase.removeChannel(_notifChannel!);
    }
    final messenger = _messenger;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      messenger?.hideCurrentSnackBar();
    });
    super.dispose();
  }

  void _subscribeRealtimeAlerts() {
    try {
      _notifChannel = supabase
          .channel('o8-owner-notifications')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            callback: (_) {
              if (!mounted) {
                return;
              }
              _reloadDebounce?.cancel();
              _reloadDebounce = Timer(const Duration(milliseconds: 300), () {
                if (mounted) {
                  _loadAlerts(silent: true);
                }
              });
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Realtime notifications subscription skipped: $e');
    }
  }

  Future<void> _loadAlerts({bool silent = false}) async {
    final hasData = _alerts.isNotEmpty || (!_loading && _error == null);
    if (!silent) {
      setState(() {
        if (hasData) {
          _refreshing = true;
        } else {
          _loading = true;
        }
        _error = null;
      });
    }
    try {
      final rows = await Api.fetchOwnerAlerts();
      if (!mounted) {
        return;
      }
      setState(() {
        _alerts = rows;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      if (hasData) {
        setState(() {
          _refreshing = false;
        });
        if (!silent) {
          _showSnack('Failed to refresh alerts: ${friendlyError(e)}',
              isError: true);
        }
      } else {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  _AlertMeta _classify(Map row) {
    final type = (row['type'] ?? '').toString().toLowerCase();
    final title = (row['title'] ?? '').toString().toLowerCase();
    final urgentFlag = row['is_urgent'] == true;

    if (type.contains('gps') ||
        type.contains('signal') ||
        title.contains('lost gps') ||
        title.contains('gps signal') ||
        title.contains('no gps')) {
      return const _AlertMeta(
        category: _AlertCategory.gpsLost,
        color: _orange,
        icon: Icons.gps_off_rounded,
        badge: 'NO GPS',
        isUrgent: true,
        isMapAlert: true,
      );
    }

    if (type.contains('geo') ||
        type.contains('map') ||
        type.contains('location') ||
        type.contains('boundary') ||
        type.contains('zone')) {
      if (type.contains('warn') ||
          type.contains('near') ||
          title.contains('near boundary') ||
          title.contains('approaching')) {
        return const _AlertMeta(
          category: _AlertCategory.geofenceWarn,
          color: _amber,
          icon: Icons.warning_amber_rounded,
          badge: 'NEAR',
          isUrgent: true,
          isMapAlert: true,
        );
      }
      if (type.contains('enter') ||
          type.contains('return') ||
          title.contains('back inside') ||
          title.contains('returned inside') ||
          title.contains('re-entered')) {
        return const _AlertMeta(
          category: _AlertCategory.geofenceReturn,
          color: _successGreen,
          icon: Icons.verified_user_outlined,
          badge: 'RETURNED',
          isUrgent: false,
          isMapAlert: true,
        );
      }
      return const _AlertMeta(
        category: _AlertCategory.geofenceExit,
        color: _red,
        icon: Icons.gpp_maybe_outlined,
        badge: 'OUTSIDE',
        isUrgent: true,
        isMapAlert: true,
      );
    }

    if (type.contains('late') ||
        type.contains('overdue') ||
        title.contains('overdue')) {
      return const _AlertMeta(
        category: _AlertCategory.overdue,
        color: _red,
        icon: Icons.schedule_rounded,
        badge: 'OVERDUE',
        isUrgent: true,
      );
    }

    if (type.contains('payment') ||
        type.contains('charge') ||
        type.contains('refund')) {
      return _AlertMeta(
        category: _AlertCategory.payment,
        color: _amber,
        icon: Icons.payments_outlined,
        badge: 'PAYMENT',
        isUrgent: urgentFlag || type.contains('fail'),
      );
    }

    if (type.contains('maint') ||
        type.contains('repair') ||
        type.contains('damage') ||
        type.contains('issue')) {
      return _AlertMeta(
        category: _AlertCategory.maintenance,
        color: _blue,
        icon: Icons.build_outlined,
        badge: 'SERVICE',
        isUrgent: urgentFlag,
      );
    }

    return _AlertMeta(
      category: _AlertCategory.other,
      color: _dark,
      icon: Icons.notifications_outlined,
      isUrgent: urgentFlag,
    );
  }

  bool _matchesFilter(Map row, _AlertFilter filter) {
    final isUnread = row['read_at'] == null;
    final category = _classify(row).category;

    switch (filter) {
      case _AlertFilter.all:
        return true;
      case _AlertFilter.unread:
        return isUnread;
      case _AlertFilter.geofence:
        return category == _AlertCategory.geofenceExit ||
            category == _AlertCategory.geofenceWarn ||
            category == _AlertCategory.geofenceReturn;
      case _AlertFilter.gps:
        return category == _AlertCategory.gpsLost;
      case _AlertFilter.overdue:
        return category == _AlertCategory.overdue;
      case _AlertFilter.payments:
        return category == _AlertCategory.payment;
    }
  }

  int _countForFilter(_AlertFilter filter) {
    return _alerts.where((a) => a is Map && _matchesFilter(a, filter)).length;
  }

  void _setReadLocally(String id, String? readAtIso) {
    for (final a in _alerts) {
      if (a is Map && a['id']?.toString() == id) {
        a['read_at'] = readAtIso;
        break;
      }
    }
  }

  Future<void> _markSingleRead(Map row) async {
    final id = row['id']?.toString();
    if (id == null || id.isEmpty || row['read_at'] != null) {
      return;
    }
    final nowIso = DateTime.now().toIso8601String();
    setState(() {
      _setReadLocally(id, nowIso);
    });
    try {
      await Api.markNotificationRead(id);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _setReadLocally(id, null);
      });
      _showSnack('Could not mark alert as read: ${friendlyError(e)}',
          isError: true);
    }
  }

  void _openLiveMap() {
    if (widget.onOpenMap != null) {
      widget.onOpenMap!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const O7LiveMapScreen(),
      ),
    );
  }

  String _extractRentalId(Map row) {
    final raw = (row['rental_id'] ?? '').toString().trim();
    if (raw.isEmpty || raw == 'null') {
      return '';
    }
    return raw;
  }

  String _extractVehicleTitle(Map row, String rentalId) {
    final title = (row['title'] ?? '').toString();
    final match = RegExp(
      r'(Scooter|Bicycle|Bike|Bubble Stick)\s+[A-Za-z0-9-]+',
      caseSensitive: false,
    ).firstMatch(title);
    if (match != null) {
      return match.group(0)!;
    }
    final codeMatch =
        RegExp(r'\b(SC|BK|BS)-?\d+\b', caseSensitive: false).firstMatch(title);
    if (codeMatch != null) {
      return codeMatch.group(0)!.toUpperCase();
    }
    return 'Rental $rentalId';
  }

  Future<void> _openRouteHistory(Map row, String rentalId) async {
    await _markSingleRead(row);
    if (!mounted) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => O7bRouteHistoryScreen(
          rentalId: rentalId,
          vehicleTitle: _extractVehicleTitle(row, rentalId),
        ),
      ),
    );
  }

  Future<void> _handleTapAlert(Map row) async {
    final snapshot = Map<String, dynamic>.from(row);
    await _markSingleRead(snapshot);
    if (!mounted) {
      return;
    }

    final meta = _classify(snapshot);
    final title = (snapshot['title'] ?? 'Alert').toString();

    // Customer report (C11): open what they wrote + their photo (ADP-230).
    final type = (snapshot['type'] ?? '').toString().toLowerCase();
    final rentalId = _extractRentalId(snapshot);
    if (type == 'issue_report' && rentalId.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReportDetailsScreen(
            rentalId: rentalId,
            alertAt: DateTime.tryParse('${snapshot['created_at']}')?.toLocal(),
          ),
        ),
      );
      return;
    }

    if (meta.isMapAlert) {
      _openLiveMap();
    } else if (meta.category == _AlertCategory.payment) {
      _showSnack('Opening payment details for: $title');
    } else {
      _showSnack(title);
    }
  }

  Future<void> _markAllRead() async {
    final unreadIds = _alerts
        .where((a) => a is Map && a['read_at'] == null && a['id'] != null)
        .map((a) => (a as Map)['id'].toString())
        .toList();

    if (unreadIds.isEmpty) {
      return;
    }

    final nowIso = DateTime.now().toIso8601String();
    setState(() {
      for (final a in _alerts) {
        if (a is Map && a['read_at'] == null) {
          a['read_at'] = nowIso;
        }
      }
    });

    try {
      await Api.markAllNotificationsRead();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        for (final id in unreadIds) {
          _setReadLocally(id, null);
        }
      });
      _showSnack('Could not mark all alerts read: ${friendlyError(e)}',
          isError: true);
      return;
    }

    if (!mounted) {
      return;
    }
    _undoBarTimer?.cancel();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final controller = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: _successGreen,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text(
              'All alerts marked as read',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'UNDO',
          textColor: Colors.white,
          onPressed: () async {
            if (!mounted) {
              return;
            }
            setState(() {
              for (final id in unreadIds) {
                _setReadLocally(id, null);
              }
            });
            try {
              await Api.markNotificationsUnread(unreadIds);
            } catch (e) {
              if (!mounted) {
                return;
              }
              _showSnack('Could not undo: ${friendlyError(e)}', isError: true);
              _loadAlerts(silent: true);
            }
          },
        ),
      ),
    );

    _undoBarTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) {
        return;
      }
      try {
        controller.close();
      } catch (_) {}
    });
  }

  String _formatTimeAgo(dynamic rawTime) {
    if (rawTime == null) {
      return '';
    }
    final dt = DateTime.tryParse(rawTime.toString())?.toLocal();
    if (dt == null) {
      return '';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative || diff.inMinutes < 1) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} min ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} hr ago';
    }
    return '${diff.inDays} d ago';
  }

  String _actionText(_AlertMeta meta) {
    if (meta.isMapAlert) {
      return 'View on map ›';
    }
    switch (meta.category) {
      case _AlertCategory.payment:
        return 'Collect payment ›';
      case _AlertCategory.overdue:
        return 'Call customer ›';
      default:
        return 'View details ›';
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _countForFilter(_AlertFilter.unread);

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.ink, AppColors.teal],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Text(
              'Alerts',
              style: inter(20, weight: FontWeight.w800, color: Colors.white),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: _markAllRead,
              child: const Text(
                'Mark all read',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
            tooltip: 'Refresh alerts',
            onPressed: (_loading || _refreshing) ? null : () => _loadAlerts(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: Colors.transparent),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildFilterBar() {
    const options = <(_AlertFilter, String)>[
      (_AlertFilter.all, 'All'),
      (_AlertFilter.unread, 'Unread'),
      (_AlertFilter.geofence, 'Geofence'),
      (_AlertFilter.gps, 'GPS'),
      (_AlertFilter.overdue, 'Overdue'),
      (_AlertFilter.payments, 'Payments'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          for (final (filter, label) in options) ...[
            _buildFilterChip(
              label: label,
              count: _countForFilter(filter),
              selected: _filter == filter,
              onTap: () => setState(() => _filter = filter),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final text = count > 0 ? '$label ($count)' : label;
    return Material(
      color: selected ? _dark : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? _dark : _border,
              width: 1.1,
            ),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : _dark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const BikeLoading();
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Failed to load alerts:\n$_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _loadAlerts,
                child: const Text('Retry', style: TextStyle(color: _dark)),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = _alerts
        .where((a) => a is Map && _matchesFilter(a, _filter))
        .cast()
        .toList();

    return Column(
      children: [
        if (_refreshing)
          const LinearProgressIndicator(minHeight: 2, color: _dark),
        _buildFilterBar(),
        Expanded(
          child: RefreshIndicator(
            color: _dark,
            onRefresh: () => _loadAlerts(),
            child: filtered.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 140),
                      Center(
                        child: Text(
                          _alerts.isEmpty
                              ? 'No alerts right now.'
                              : 'No alerts match this filter.',
                          style: const TextStyle(color: _muted, fontSize: 14),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final rawRow = filtered[index];
                      final row = Map<String, dynamic>.from(rawRow);
                      return _buildAlertCard(row);
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildAlertCard(Map<String, dynamic> row) {
    final isUnread = row['read_at'] == null;
    final meta = _classify(row);
    final isHighlighted = isUnread || meta.isUrgent;
    final title = (row['title'] ?? 'Alert').toString();
    final detail = (row['body'] ?? row['message'] ?? '').toString();
    final timeLabel = _formatTimeAgo(row['created_at']);
    final rentalId = _extractRentalId(row);
    final showRouteButton = meta.isMapAlert && rentalId.isNotEmpty;

    final borderColor =
        isUnread ? meta.color : (meta.isUrgent ? _dark : _border);

    return InkWell(
      onTap: () => _handleTapAlert(row),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUnread ? meta.color.withValues(alpha: 0.04) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: borderColor,
            width: isHighlighted ? 1.4 : 1.1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: meta.color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(meta.icon, size: 17, color: meta.color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isUnread)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: meta.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _dark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            timeLabel,
                            style: const TextStyle(fontSize: 11, color: _muted),
                          ),
                        ],
                      ),
                      if (meta.badge != null || rentalId.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (meta.badge != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: meta.color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  meta.badge!,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: meta.color,
                                  ),
                                ),
                              ),
                            if (rentalId.isNotEmpty)
                              Text(
                                rentalId,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _muted,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: _muted,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _actionText(meta),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: meta.isMapAlert ? meta.color : _dark,
                  ),
                ),
                if (showRouteButton)
                  InkWell(
                    onTap: () => _openRouteHistory(row, rentalId),
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.route_rounded, size: 15, color: _dark),
                          SizedBox(width: 4),
                          Text(
                            'View route ›',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _dark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? _red : _successGreen,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        duration: const Duration(seconds: 2),
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
