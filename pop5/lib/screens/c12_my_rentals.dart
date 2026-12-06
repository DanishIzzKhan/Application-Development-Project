import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../services/customer_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/nav_icon.dart';
import 'c3_vehicles.dart';
import 'c8_receipt.dart';
import 'c9_active_rental.dart';
import 'c12b_booking_pass.dart';
import 'c13_notifications.dart';
import 'c14_settings.dart';

class MyRentalsScreen extends StatefulWidget {
  const MyRentalsScreen({super.key});

  @override
  State<MyRentalsScreen> createState() => _MyRentalsScreenState();
}

class _MyRentalsScreenState extends State<MyRentalsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _current = [];
  List<Map<String, dynamic>> _past = [];
  int _unread = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _current.isNotEmpty) setState(() {});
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
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) throw Exception('Not logged in');

      final rows = await Supabase.instance.client
          .from('rentals')
          .select('*, vehicles(*)')
          .eq('customer_id', userId)
          .order('scheduled_start_time', ascending: false);
      final unread = await Api.fetchUnreadCount();
      final currentList = <Map<String, dynamic>>[];
      final pastList = <Map<String, dynamic>>[];

      for (final r in rows) {
        final item = Map<String, dynamic>.from(r);
        final status = (item['status'] ?? '').toString();
        if (status == 'pending_payment' ||
            status == 'ready' ||
            status == 'checked_in' ||
            status == 'active') {
          currentList.add(item);
        } else if (status == 'completed' ||
            status == 'cancelled' ||
            status == 'expired') {
          pastList.add(item);
        }
      }

      if (!mounted) return;
      setState(() {
        _current = currentList;
        _past = pastList;
        _unread = unread;
      });
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// vehicles has no name column: show e.g. "Bicycle BK-01".
  String _vehicleName(Map<String, dynamic> b) {
    final v = b['vehicles'];
    return v == null ? 'Vehicle' : '${v['type']} ${v['id']}';
  }

  String _remainingLabel(String? endIso) {
    if (endIso == null) return 'Active · tracked';
    final end = DateTime.tryParse(endIso);
    if (end == null) return 'Active · tracked';
    final d = end.difference(DateTime.now());
    if (d.isNegative) return 'Overdue · tracked';
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    return '${d.inHours}:$m left · tracked';
  }

  String _durationLabel(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h == 0) return '$m min';
    return '$h hr $m min';
  }

  String _dateOnly(String? iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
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

  Future<void> _openCurrent(Map<String, dynamic> booking) async {
    final id = booking['id'].toString();
    final status = (booking['status'] ?? '').toString();

    if (status == 'pending_payment' || status == 'ready') {
      // Waiting for the counter payment, or paid and waiting for handover:
      // show the QR pass (it updates by itself when the owner confirms).
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => BookingPassScreen(rentalId: id)),
      );
      if (mounted) _load();
      return;
    }

    // Running rental: C9 switches itself to the 10-minute and overdue looks.
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ActiveRentalScreen(bookingId: id)),
    );
    if (mounted) _load();
  }

  /// Booking reference shown to the customer (rentals.booking_code).
  String _reference(Map<String, dynamic> b) {
    final code = (b['booking_code'] ?? '').toString().toUpperCase();
    return code.isEmpty ? b['id'].toString() : code;
  }

  /// Cancel a booking that has not started (pending payment, or paid and waiting).
  Future<void> _cancel(Map<String, dynamic> b) async {
    final id = b['id'].toString();
    final paid = b['status'] == 'ready';
    final total = ((b['total_amount'] ?? 0) as num).toStringAsFixed(2);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel this booking?',
            style: inter(18, weight: FontWeight.w700)),
        content: Text(
          paid
              ? 'You already paid RM $total. The booking will be cancelled and the shop will be told to refund you.'
              : 'The booking will be cancelled and the vehicle released.',
          style: inter(14, color: AppColors.text2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Keep booking',
                style: inter(14, color: AppColors.text2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Cancel booking',
                style: inter(14, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      final refund = await CustomerApi.cancelBooking(id);
      if (!mounted) return;
      showToast(
          context,
          refund > 0
              ? 'Booking cancelled. The shop will refund RM ${refund.toStringAsFixed(2)}.'
              : 'Booking cancelled.');
    } on PostgrestException catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (e) {
      if (mounted) showToast(context, 'Could not cancel: $e');
    }
    if (mounted) _load();
  }

  void _openReceipt(String bookingId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ReceiptScreen(bookingId: bookingId)),
    );
  }

  void _switchTab(int index) {
    if (index == 1) return;
    final Widget dest = switch (index) {
      0 => const VehiclesScreen(),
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
    return Scaffold(
      appBar: const AppHeader(title: 'My rentals', showBack: false),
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
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(top: 64),
                        child: Center(
                          child:
                              CircularProgressIndicator(color: AppColors.dark),
                        ),
                      )
                    else if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: Column(
                          children: [
                            Text('Could not load rentals.\n$_error',
                                textAlign: TextAlign.center,
                                style: inter(14, color: AppColors.text2)),
                            TextButton(
                              onPressed: _load,
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Text('Current',
                          style: inter(14, weight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      if (_current.isEmpty)
                        _emptyCard('No active or pending rentals.')
                      else
                        _groupedCard(
                          children: _current.map((b) {
                            final vehicleName = _vehicleName(b);
                            final isPending = b['status'] == 'pending_payment';
                            final isReady = b['status'] == 'ready';
                            final subtitle = isPending
                                ? 'Waiting for payment · pay at counter'
                                : isReady
                                    ? 'Paid · ready for handover'
                                    : _remainingLabel(
                                        b['scheduled_end_time']?.toString());

                            return _rentalRow(
                              icon: isPending || isReady
                                  ? Icons.receipt_long_outlined
                                  : Icons.timer_outlined,
                              title: vehicleName,
                              subtitle: subtitle,
                              buttonLabel: isPending
                                  ? 'View'
                                  : isReady
                                      ? 'Show pass'
                                      : 'Open',
                              filled: !(isPending || isReady),
                              onPressed: () => _openCurrent(b),
                              reference: _reference(b),
                              onCancel: (isPending || isReady)
                                  ? () => _cancel(b)
                                  : null,
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 20),
                      Text('Past rentals',
                          style: inter(14, weight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      if (_past.isEmpty)
                        _emptyCard('No past rentals yet.')
                      else
                        _groupedCard(
                          children: _past.map((b) {
                            final vehicleName = _vehicleName(b);
                            final dateStr =
                                _dateOnly(b['scheduled_start_time']?.toString());
                            final mins = ((b['blocks_booked'] ?? 1) as num).toInt() * 20;
                            final total = ((b['total_amount'] ?? 0.0) as num)
                                .toStringAsFixed(2);

                            return _rentalRow(
                              icon: Icons.pedal_bike,
                              title: vehicleName,
                              subtitle: b['status'] == 'completed'
                                  ? '$dateStr · ${_durationLabel(mins)} · RM $total'
                                  : '${b['status'] == 'cancelled' ? 'Cancelled' : 'Expired'} · $dateStr',
                              reference: _reference(b),
                              buttonLabel:
                                  b['status'] == 'completed' ? 'Receipt' : null,
                              filled: false,
                              onPressed: () => _openReceipt(b['id'].toString()),
                            );
                          }).toList(),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            _CustomerBottomNav(
              currentIndex: 1,
              unread: _unread,
              onSelect: _switchTab,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard(String text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider, width: 1.5),
      ),
      child: Text(text, style: inter(13, color: AppColors.text2)),
    );
  }

  Widget _groupedCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider, width: 1.5),
      ),
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, thickness: 1, color: AppColors.divider),
            children[i],
          ],
        ],
      ),
    );
  }

  Widget _rentalRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onPressed,
    String? buttonLabel, // null = no button (cancelled / expired)
    bool filled = false,
    String? reference,
    VoidCallback? onCancel,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 22, color: AppColors.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: inter(15, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: inter(12, color: AppColors.text2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (reference != null) ...[
                  const SizedBox(height: 2),
                  Text('Ref: $reference',
                      style: inter(12, color: AppColors.hint),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
                if (onCancel != null) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onCancel,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text('Cancel booking',
                          style: inter(12, weight: FontWeight.w600)
                              .copyWith(decoration: TextDecoration.underline)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (buttonLabel != null) ...[
            const SizedBox(width: 10),
            SizedBox(
              height: 36,
              child: filled
                  ? FilledButton(
                      onPressed: onPressed,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.dark,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(buttonLabel,
                          style: inter(13,
                              weight: FontWeight.w600, color: Colors.white)),
                    )
                  : OutlinedButton(
                      onPressed: onPressed,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(
                            color: AppColors.dark, width: 1.5),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(buttonLabel,
                          style: inter(13,
                              weight: FontWeight.w600, color: AppColors.ink)),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CustomerBottomNav extends StatelessWidget {
  final int currentIndex;
  final int unread;
  final ValueChanged<int> onSelect;

  const _CustomerBottomNav({
    required this.currentIndex,
    required this.unread,
    required this.onSelect,
  });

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
          _item(Icons.pedal_bike, 'Rent', 0),
          _item(Icons.receipt_long_outlined, 'My rentals', 1),
          _item(Icons.notifications_none, 'Notifications', 2, badge: unread),
          _item(Icons.settings_outlined, 'Settings', 3),
        ],
      ),
    );
  }

  Widget _item(IconData icon, String label, int index, {int badge = 0}) {
    final current = currentIndex == index;
    final color = current ? AppColors.ink : AppColors.hint;
    return Expanded(
      child: InkWell(
        onTap: () => onSelect(index),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                NavIcon(icon: icon, color: color, badge: badge),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: inter(11,
                      weight: current ? FontWeight.w700 : FontWeight.w400,
                      color: color),
                ),
              ],
            ),
            
          ],
        ),
      ),
    );
  }
}