import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/active_rental.dart';
import '../services/api.dart';
import '../services/location_reporter.dart';
import '../theme.dart';
import '../widgets/app_nav.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c3_vehicles.dart';
import 'c8_receipt.dart';
import 'c9d_pay_late_charge.dart';
import 'c10_extend_rental.dart';
import 'c11_report_problem.dart';
import 'c12_my_rentals.dart';
import 'c13_notifications.dart';
import 'c14_settings.dart';

/// C9 Active rental. One screen with three looks that switch by themselves
/// as the clock runs:
///   more than 10 min left -> C9, 10 min or less -> C9b, past the end -> C9c.
///
/// It also checks the booking every few seconds, so it follows the owner:
///   owner taps "Returned" -> the timer stops, "the shop is checking it"
///   owner ends the rental -> "Your rental has ended" and the receipt opens.
class ActiveRentalScreen extends StatefulWidget {
  final String bookingId; // rentals.id
  const ActiveRentalScreen({super.key, required this.bookingId});

  @override
  State<ActiveRentalScreen> createState() => _ActiveRentalScreenState();
}

class _ActiveRentalScreenState extends State<ActiveRentalScreen> {
  /// From the GPS check: 'inside' | 'near' | 'outside' | 'denied' | 'stopped'.
  String _geo = 'pending';
  LocationReporter? _gps;
  bool get _nearBoundary => _geo == 'near';
  bool get _outsideBoundary => _geo == 'outside';
  bool get _locationOff => _geo == 'denied';
  bool get _insideBoundary => _geo == 'inside';

  ActiveRental? _r;
  String? _error;
  bool _loading = true;
  int _unread = 0;
  DateTime _now = DateTime.now();
  Timer? _ticker;
  Timer? _poll; // checks the booking for the owner's Returned / End

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _poll = Timer.periodic(
        const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poll?.cancel();
    _gps?.stop();
    super.dispose();
  }

  /// [silent] = the 5-second check: no spinner, errors ignored.
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final row = await supabase
          .from('rentals')
          .select('*, vehicles(id, type)')
          .eq('id', widget.bookingId)
          .single();
      if (!mounted) return;
      if (row['status'] == 'completed') {
        _rentalEnded();
        return;
      }
      final unread = silent ? _unread : await Api.fetchUnreadCount();
      if (!mounted) return;
      setState(() {
        _r = ActiveRental.fromMap(row);
        _unread = unread;
      });
      _startGps();
    } catch (e) {
      if (!silent && mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  /// Sends the phone's position to the shop while the rental is running.
  void _startGps() {
    if (_gps != null) return;
    final r = _r;
    if (r == null || r.actualEnd != null) return;
    _gps = LocationReporter(
      rentalId: widget.bookingId,
      onStatus: (s) {
        if (mounted && s != _geo) setState(() => _geo = s);
      },
    )..start();
  }

  /// The owner ended the rental: stop checking and show the receipt.
  void _rentalEnded() {
    _gps?.stop();
    _poll?.cancel();
    _ticker?.cancel();
    showToast(context, 'Your rental has ended.');
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ReceiptScreen(bookingId: widget.bookingId)));
  }

  Future<void> _extend() async {
    final r = _r;
    if (r == null) return;
    final ok = await showExtendSheet(context, r);
    if (ok == true && mounted) {
      showToast(context, 'Rental extended.');
      _load();
    }
  }

  void _report() {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReportProblemScreen(bookingId: widget.bookingId)));
  }

  void _payLate() {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PayLateChargeScreen(rentalId: widget.bookingId)));
  }

  void _openTab(int index) {
    final Widget dest = switch (index) {
      0 => const VehiclesScreen(),
      1 => const MyRentalsScreen(),
      2 => const NotificationsScreen(),
      _ => const SettingsScreen(),
    };
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => dest,
        transitionDuration: Duration.zero,
      ),
      (_) => false,
    );
  }

  String _hms(Duration d) {
    final s = d.inSeconds.abs();
    final h = s ~/ 3600;
    final m = ((s % 3600) ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$h:$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppHeader(title: r?.vehicleName ?? 'Rental', showBack: false),
      bottomNavigationBar: SafeArea(
        child: CustomerNavBar(
            currentIndex: 1, unread: _unread, onSelect: _openTab),
      ),
      body: SafeArea(
        child: _loading && r == null
            ? const BikeLoading()
            : r == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('Could not load this rental.\n$_error',
                              textAlign: TextAlign.center,
                              style: inter(14, color: AppColors.text2)),
                        ),
                        TextButton(
                            onPressed: _load, child: const Text('Try again')),
                      ],
                    ),
                  )
                : _content(r),
      ),
    );
  }

  Widget _content(ActiveRental r) {
    // Once the owner taps "Returned", the clock stops at the return time.
    final returned = r.actualEnd != null;
    final at = r.actualEnd ?? _now;
    final left = r.timeLeft(at);
    final overdue = left.isNegative;
    final tenMin = !returned && !overdue && left <= const Duration(minutes: 10);
    final lateBy = r.lateBy(at);
    final fraction = overdue
        ? 0.0
        : (left.inSeconds / r.bookedDuration.inSeconds).clamp(0.0, 1.0);
    final blocks = r.lateBlocks(at);
    final minsLeft = (left.inSeconds / 60).ceil();

    return FormScroll(
      children: [
        // ---- banner ----
        if (returned)
          _banner(Icons.check_circle_outline,
              'Vehicle returned at ${clockLabel(r.actualEnd!)}.',
              ' The shop is checking it and will end your rental.',
              AppColors.green, AppColors.greenSoft)
        else if (overdue)
          _banner(Icons.warning_amber_rounded, 'Overdue.',
              ' Please return the vehicle to the shop now.',
              AppColors.red, AppColors.redSoft)
        else if (tenMin)
          _banner(Icons.timer_outlined,
              '$minsLeft minute${minsLeft == 1 ? '' : 's'} left.',
              ' Head back to the shop or extend now.',
              AppColors.amber, AppColors.amberSoft)
        else if (_outsideBoundary)
          _banner(Icons.location_off_outlined, 'You are outside the allowed area.',
              ' Please bring the vehicle back now.',
              AppColors.red, AppColors.redSoft)
        else if (_nearBoundary)
          _banner(Icons.location_on_outlined, 'Near the park boundary.',
              ' Please turn back.', AppColors.orange, AppColors.orangeSoft)
        else if (_locationOff)
          _banner(Icons.location_disabled_outlined, 'Location is off.',
              ' Turn it on so the shop can see where the vehicle is.',
              AppColors.amber, AppColors.amberSoft)
        else if (_insideBoundary)
          _banner(Icons.location_on_outlined, 'You are inside the park area.',
              ' Location is shared with the shop.',
              AppColors.green, AppColors.greenSoft),
        if (returned ||
            overdue ||
            tenMin ||
            _nearBoundary ||
            _outsideBoundary ||
            _locationOff ||
            _insideBoundary)
          const SizedBox(height: 14),

        // ---- countdown ring (in a white card) ----
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: AppColors.softShadow,
          ),
          child: Column(
            children: [
        Center(
          child: SizedBox(
            width: 190,
            height: 190,
            child: CustomPaint(
              painter: _RingPainter(
                  fraction: fraction,
                  dashed: overdue,
                  color: overdue
                      ? AppColors.red
                      : tenMin
                          ? AppColors.amber
                          : AppColors.teal),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                      overdue
                          ? Icons.warning_amber_rounded
                          : Icons.timer_outlined,
                      size: 26,
                      color: overdue
                          ? AppColors.red
                          : tenMin
                              ? AppColors.amber
                              : AppColors.teal),
                  const SizedBox(height: 6),
                  Text(overdue ? '+${_hms(lateBy)}' : _hms(left),
                      style: inter(overdue ? 26 : 32, weight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(overdue ? 'overdue' : 'remaining',
                      style: inter(13, color: AppColors.text2)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!overdue)
          Text('Return by ${clockLabel(r.end)}',
              textAlign: TextAlign.center,
              style: inter(13, weight: FontWeight.w600)),
            ],
          ),
        ),

        // ---- extra charge card (overdue only) ----
        if (overdue) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(returned ? 'Late charge' : 'Auto-charged so far',
                        style: inter(14, weight: FontWeight.w600)),
                    Text(
                        blocks == 0
                            ? 'None yet'
                            : '$blocks × ${rmOrX(r.lateRate)}',
                        style: inter(14, weight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  returned
                      ? (blocks == 0
                          ? 'Returned within the ${r.graceMinutes} min free period. Nothing to pay.'
                          : 'Pay ${rmOrX(r.lateCharge(at))} at the counter.')
                      : blocks == 0
                      ? 'You are inside the ${r.graceMinutes} min free period. Charges start after ${clockLabel(r.nextChargeAt(_now))}.'
                      : 'Charged automatically to your saved card. Return by ${clockLabel(r.nextChargeAt(_now))} to avoid the next ${rmOrX(r.lateRate)} charge.',
                  style: inter(12, color: AppColors.text2),
                ),
                if (!returned) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: _payLate,
                    child: Text('Charge failed? Pay here ›',
                        style: inter(13, weight: FontWeight.w600)),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),

        // ---- map placeholder ----
        _mapBox(overdue ? 130 : 150),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.location_on_outlined, size: 16),
            const SizedBox(width: 6),
            Text(_locationOff ? 'Location sharing off' : 'Location sharing on',
                style: inter(13, color: AppColors.dark)),
          ],
        ),

        const Spacer(),
        const SizedBox(height: 14),

        // ---- actions (none when overdue or returned: no more extending) ----
        if (!overdue && !returned)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: tenMin
                      ? FilledButton(
                          onPressed: _extend,
                          style: _filledStyle,
                          child: Text('Extend 20 min',
                              style: inter(15,
                                  weight: FontWeight.w600,
                                  color: Colors.white)),
                        )
                      : OutlinedButton(
                          onPressed: _extend,
                          style: _outlinedStyle,
                          child: Text('Extend 20 min',
                              style: inter(15, weight: FontWeight.w600)),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _report,
                    style: _outlinedStyle,
                    child: Text('Report a problem',
                        style: inter(15, weight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          )
        else
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: _report,
              style: _outlinedStyle,
              child: Text('Report a problem',
                  style: inter(15, weight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }

  ButtonStyle get _outlinedStyle => OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.teal, width: 1.5),
        foregroundColor: AppColors.teal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );

  ButtonStyle get _filledStyle => FilledButton.styleFrom(
        backgroundColor: AppColors.teal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );

  Widget _banner(IconData icon, String bold, String rest, Color tint, Color soft) {
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: tint),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: inter(13.5, color: AppColors.ink),
                  children: [
                    TextSpan(
                        text: bold, style: inter(13.5, weight: FontWeight.w800)),
                    TextSpan(text: rest),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapBox(double height) {
    return SizedBox(
      height: height,
      child: DashedBox(
        height: height,
        radius: 10,
        child: SizedBox.expand(
          child: Stack(
            children: [
              Positioned(
                left: 14,
                top: 8,
                child: Text('Allowed area',
                    style: inter(12, color: AppColors.text2)),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 32, 28, 14),
                  child: CustomPaint(painter: _DashedOutline(radius: 45)),
                ),
              ),
              Align(
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: const BoxDecoration(
                          color: AppColors.dark, shape: BoxShape.circle),
                    ),
                    const SizedBox(height: 2),
                    Text('You', style: inter(12, weight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Track + arc (remaining time), or a dashed ring when overdue.
class _RingPainter extends CustomPainter {
  final double fraction;
  final bool dashed;
  final Color color;
  _RingPainter(
      {required this.fraction, required this.dashed, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - stroke / 2,
    );
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.divider;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = dashed ? StrokeCap.butt : StrokeCap.round
      ..color = color;

    canvas.drawArc(rect, 0, 2 * math.pi, false, track);
    if (dashed) {
      const dashes = 28;
      const step = 2 * math.pi / dashes;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(rect, -math.pi / 2 + i * step, step * 0.55, false, arc);
      }
    } else if (fraction > 0) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, arc);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.fraction != fraction || old.dashed != dashed || old.color != color;
}

/// Dashed rounded outline (the park boundary on the map placeholder).
class _DashedOutline extends CustomPainter {
  final double radius;
  _DashedOutline({required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
              Offset.zero & size, Radius.circular(radius))
          .deflate(1));
    for (final m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedOutline old) => old.radius != radius;
}



