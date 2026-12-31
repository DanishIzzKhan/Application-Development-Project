import 'dart:async';

import '../widgets/auto_refresh.dart';
import '../widgets/bike_loader.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../models/rental.dart';
import '../services/owner_api.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/rental_widgets.dart';
import 'o3b_scan_booking.dart';
import 'o3d_rental_history.dart';
import 'o4_walk_in_booking.dart';
import 'o5_start_rental.dart';
import 'o6_end_rental.dart';

/// O3 Rentals — the "Rentals" tab inside OwnerShell (bottom bar comes from the shell).
///
/// Shows real bookings from Supabase (OwnerApi.fetchOpenRentals). Pull down
/// to refresh. Walk-ins made on O4 are saved there and show up here too.
class RentalsScreen extends StatefulWidget {
  const RentalsScreen({super.key});

  @override
  State<RentalsScreen> createState() => RentalsScreenState();
}

class RentalsScreenState extends State<RentalsScreen>
    with AutoRefresh<RentalsScreen> {
  /// Bookings loaded from Supabase.
  List<OwnerRental> _dbRentals = [];

  /// Only in the app: walk-ins from O4 (not saved yet), or the sample
  /// rentals when AppConfig.uiPreviewMode is on.
  List<OwnerRental> _appOnly =
      AppConfig.uiPreviewMode ? sampleOwnerRentals() : [];

  bool _loading = !AppConfig.uiPreviewMode;
  bool _loadFailed = false;

  List<OwnerRental> get _rentals => [..._dbRentals, ..._appOnly];

  List<OwnerRental> _withStatus(List<String> statuses) =>
      _rentals.where((r) => statuses.contains(r.status)).toList();

  /// Redraws every minute, so a rental moves to "Overdue" as soon as its
  /// end time passes (ADP-228).
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    if (!AppConfig.uiPreviewMode) {
      _load();
      startAutoRefresh();
    }
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    stopAutoRefresh();
    _clock?.cancel();
    super.dispose();
  }

  @override
  int? get ownerTabIndex => 1;

  @override
  Future<void> silentRefresh() => _load(silent: true);

  /// Overdue = started, not returned yet, and past its end time. Walk-ins
  /// and app bookings alike; the same rule as the overdue alert (ADP-215).
  bool _isOverdue(OwnerRental r, DateTime now) =>
      r.status == 'active' && !r.isReturned && r.minutesLate(now) > 0;

  /// (Re)loads the bookings from Supabase.
  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loadFailed = false);
    try {
      final rows = await OwnerApi.fetchOpenRentals();
      if (!mounted) return;
      setState(() {
        _dbRentals = rows;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Rentals: could not load bookings. $e');
      if (silent) return; // keep the list that is on screen
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  /// Replaces one app-only rental (walk-in / sample) with [update].
  void _updateAppOnly(String id, OwnerRental Function(OwnerRental) update) {
    setState(() {
      _appOnly = [for (final r in _appOnly) r.id == id ? update(r) : r];
    });
  }

  /// Opens O5. If the owner tapped "Start rental", O5 returns true and the
  /// row moves from "Waiting"/"Ready" to "Active".
  Future<void> _openStart(OwnerRental rental) async {
    final started = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => StartRentalScreen(rental: rental)),
    );
    if (started != true || !mounted) return;
    if (rental.fromDatabase) {
      await _load(); // the database now says 'active'
    } else {
      _updateAppOnly(rental.id, (r) => r.startedAt(DateTime.now()));
    }
  }

  /// Opens O4. When the owner creates the booking, O4 returns the new
  /// walk-in rental: add it to "Ready for handover", then open O5 for it.
  Future<void> _openWalkIn() async {
    final rental = await Navigator.of(context).push<OwnerRental>(
      MaterialPageRoute(builder: (_) => const WalkInBookingScreen()),
    );
    if (rental == null || !mounted) return;
    if (rental.fromDatabase) {
      await _load(); // the new walk-in is now under Ready for handover
    } else {
      setState(() => _appOnly = [..._appOnly, rental]);
    }
    if (!mounted) return;
    await _openStart(rental);
  }

  /// One tap the moment the vehicle physically arrives: saves the time,
  /// stops further late charges, and lets the owner do O6 later.
  Future<void> _markReturned(OwnerRental rental) async {
    final at = DateTime.now();
    if (rental.fromDatabase) {
      try {
        await OwnerApi.markReturned(rental.id); // owner_mark_returned
      } catch (e) {
        debugPrint('Returned failed: $e');
        if (mounted) {
          showTopNotice(context,
              title: "Couldn't save the return time",
              lines: ['Check your internet connection and try again.'],
              type: NoticeType.error);
        }
        return;
      }
      if (!mounted) return;
      await _load();
    } else {
      _updateAppOnly(rental.id, (r) => r.markedReturned(at));
    }
    if (!mounted) return;
    showTopNotice(context,
        title: '${rental.vehicleName} back at ${formatClock(at)}',
        lines: ['Tap End when you are ready to check it.'],
        type: NoticeType.success);
  }

  /// Opens O6. If the owner ends the rental, O6 returns true and the
  /// row is removed from "Active".
  Future<void> _openEnd(OwnerRental rental) async {
    final ended = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EndRentalScreen(rental: rental)),
    );
    if (ended != true || !mounted) return;
    if (rental.fromDatabase) {
      await _load(); // the database now says 'completed'
    } else {
      setState(
          () => _appOnly = _appOnly.where((r) => r.id != rental.id).toList());
    }
  }

  /// Called by the Scan button in the owner bottom bar.
  void openScan() => _openScan();

  /// Opens O3b. When a booking is scanned (or its code typed), O3b returns
  /// it and Start rental (O5) opens for it.
  Future<void> _openScan() async {
    final rental = await Navigator.of(context).push<OwnerRental>(
      MaterialPageRoute(builder: (_) => ScanBookingScreen(rentals: _rentals)),
    );
    if (rental == null || !mounted) return;
    await _openStart(rental);
  }

  /// Opens the rental history (all past rentals, app + walk-in).
  void _openHistory() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RentalHistoryScreen()),
    );
  }

  /// Shown instead of the three lists while loading or after an error.
  Widget? _status() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: BikeLoading(),
      );
    }
    if (_loadFailed && _dbRentals.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Text("Couldn't load bookings",
                style: inter(15, weight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Check your internet connection.',
                style: inter(13, color: AppColors.text2)),
            const SizedBox(height: 12),
            SmallButton(label: 'Try again', onPressed: _load),
          ],
        ),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final waiting = _withStatus(['pending_payment']);
    final ready = _withStatus(['ready', 'checked_in']);
    // Late rentals get their own section at the top (ADP-228).
    final overdue =
        _withStatus(['active']).where((r) => _isOverdue(r, now)).toList();
    final active =
        _withStatus(['active']).where((r) => !_isOverdue(r, now)).toList();
    final status = _status();

    return Scaffold(
      body: Column(
        children: [
          _header(waiting.length + ready.length + active.length + overdue.length,
              overdue.length),
          Expanded(
            child: RefreshIndicator(
        color: AppColors.dark,
        onRefresh: AppConfig.uiPreviewMode ? () async {} : _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _openHistory, // rental history (ADP-171)
                icon: const Icon(Icons.history, color: AppColors.dark),
                label: Text('History & receipts',
                    style: inter(15, weight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.dark,
                  side: const BorderSide(color: AppColors.border, width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (status != null)
              status
            else ...[
              // ---- Overdue -> call the customer, then Returned (ADP-228) ----
              if (overdue.isNotEmpty) ...[
                _SectionHead('Overdue', overdue.length, alert: true),
                for (final r in overdue) _activeRow(r, now),
                const SizedBox(height: 22),
              ],

              // ---- Waiting for payment -> O5 ----
              _SectionHead('Waiting for payment', waiting.length),
              for (final r in waiting)
                _RentalRow(
                  title: r.title,
                  subtitle: 'Pay at counter · ${r.totalLabel}',
                  button: SmallButton(
                      label: 'Open', onPressed: () => _openStart(r)),
                  onTap: () => _openStart(r),
                ),
              if (waiting.isEmpty) const _EmptyRow(),
              const SizedBox(height: 22),

              // ---- Ready for handover -> O5 ----
              _SectionHead('Ready for handover', ready.length),
              for (final r in ready)
                _RentalRow(
                  title: r.title,
                  subtitle:
                      '${r.paidOnline ? 'Paid online' : 'Paid at counter'} · ${r.durationLabel}',
                  button: SmallButton(
                      label: 'Start', onPressed: () => _openStart(r)),
                  onTap: () => _openStart(r),
                ),
              if (ready.isEmpty) const _EmptyRow(),
              const SizedBox(height: 22),

              // ---- Active -> O6 ----
              _SectionHead('Active', active.length),
              for (final r in active) _activeRow(r, now),
              if (active.isEmpty) const _EmptyRow(),
            ],
          ],
        ),
            ),
          ),
        ],
      ),
    );
  }

  /// One active (or overdue) rental row.
  Widget _activeRow(OwnerRental r, DateTime now) {
    return _RentalRow(
      title: r.title,
      subtitle: _activeLine(r, now),
      badge: r.isReturned
          ? const RentalBadge('RETURNED', filled: false)
          : (_isOverdue(r, now) ? const RentalBadge('OVERDUE') : null),
      // Step 1: "Returned" the moment the vehicle arrives (saves the time).
      // Step 2: "End" to check condition and charges on O6.
      button: r.isReturned
          ? SmallButton(
              label: 'End',
              onPressed: () => _openEnd(r), // O6
            )
          : SmallButton(
              label: 'Returned',
              primary: false,
              onPressed: () => _markReturned(r),
            ),
      onTap: () => _openEnd(r), // O6
    );
  }

  Widget _header(int openCount, int overdueCount) {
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
                    Text('Rentals',
                        style: inter(26, weight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text(
                        '$openCount open right now'
                        '${overdueCount > 0 ? ' · $overdueCount overdue' : ''}',
                        style: inter(13,
                            weight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.8))),
                  ],
                ),
              ),
              Pressable(
                onTap: _openWalkIn, // O4
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text('+ Walk-in',
                      style: inter(13, weight: FontWeight.w700, color: AppColors.dark)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Second line of an active row, e.g. "+0:10 late · 1 block auto-charged".
  String _activeLine(OwnerRental r, DateTime now) {
    if (r.isReturned) return _returnedLine(r);
    final late = r.minutesLate(now);
    if (late == 0) return 'Until ${formatClock(r.scheduledEnd)}';
    if (r.isWalkIn) {
      return '${formatLate(late)} overdue · extra ${formatRM(r.lateCharge(now))} · not tracked';
    }
    final blocks = r.lateBlocks(now);
    if (blocks == 0) return '${formatLate(late)} late · in grace period';
    // Real bookings: no automatic card charge yet, so the late charge is
    // collected when the rental ends.
    if (r.fromDatabase) {
      return '${formatLate(late)} late · ${_blocks(blocks)} · ${formatRM(r.lateCharge(now))}';
    }
    return '${formatLate(late)} late · ${_blocks(blocks)} auto-charged';
  }

  /// Second line once "Returned" was tapped: the time is frozen there,
  /// e.g. "Back 3:34 pm · on time" or "Back 3:40 pm · +0:10 late".
  String _returnedLine(OwnerRental r) {
    final at = r.returnedAt!;
    final back = 'Back ${formatClock(at)}';
    final late = r.minutesLate(at);
    if (late == 0) return '$back · on time · tap End to check';
    final blocks = r.lateBlocks(at);
    if (blocks == 0) return '$back · ${formatLate(late)} late (grace)';
    if (r.isWalkIn || r.fromDatabase) {
      return '$back · ${formatLate(late)} late · ${formatRM(r.lateCharge(at))} to collect';
    }
    return '$back · ${formatLate(late)} late · ${_blocks(blocks)} charged';
  }

  /// "1 late block" / "3 late blocks".
  String _blocks(int n) => '$n late block${n == 1 ? '' : 's'}';
}

/// One list row: two lines of text, optional badge, button on the right,
/// divider underneath. Tapping the whole row does the same as the button.
class _RentalRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget button;
  final Widget? badge;
  final VoidCallback onTap;

  const _RentalRow({
    required this.title,
    required this.subtitle,
    required this.button,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
      onTap: onTap,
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: inter(15, weight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: inter(13, color: AppColors.text2)),
                ],
              ),
            ),
            if (badge != null) ...[badge!, const SizedBox(width: 8)],
            button,
          ],
        ),
      ),
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  final String title;
  final int count;
  final bool alert; // red title and count (Overdue)
  const _SectionHead(this.title, this.count, {this.alert = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (alert) ...[
            const Icon(Icons.warning_amber_rounded,
                color: AppColors.red, size: 20),
            const SizedBox(width: 6),
          ],
          Text(title,
              style: inter(16,
                  weight: FontWeight.w800,
                  color: alert ? AppColors.red : AppColors.ink)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(
              color: alert
                  ? AppColors.redSoft
                  : (count > 0 ? AppColors.tealSoft : AppColors.divider),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text('$count',
                style: inter(12,
                    weight: FontWeight.w700,
                    color: alert
                        ? AppColors.red
                        : (count > 0 ? AppColors.dark : AppColors.hint))),
          ),
        ],
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Center(
        child: Text('None right now', style: inter(13, color: AppColors.hint)),
      ),
    );
  }
}
