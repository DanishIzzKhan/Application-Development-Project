import 'package:flutter/material.dart';

import '../models/vehicle.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vehicle_photo.dart';
import 'c6_payment.dart';

enum _StartMode { none, now, later }

class BookVehicleScreen extends StatefulWidget {
  final Vehicle vehicle;
  const BookVehicleScreen({super.key, required this.vehicle});

  @override
  State<BookVehicleScreen> createState() => _BookVehicleScreenState();
}

class _BookVehicleScreenState extends State<BookVehicleScreen> {
  static const _step = 20; // minutes per tap
  static const _minMinutes = 20;
  static const _maxMinutes = 480;

  // Nothing is pre-selected: the customer must choose a start and a duration.
  _StartMode _mode = _StartMode.none;
  DateTime? _start; // only used when _mode == later
  int _minutes = 0; // 0 = not chosen yet
  bool _agreed = false;
  ShopRules? _rules;

  @override
  void initState() {
    super.initState();
    Api.fetchShopRules().then((r) {
      if (mounted) setState(() => _rules = r);
    }).catchError((_) {});
  }

  int get _blocks => _minutes ~/ _step;
  double get _total => _blocks * widget.vehicle.pricePer20Min;

  String get _durationLabel => _minutes == 0
      ? 'Select duration'
      : '${_minutes ~/ 60} hr ${_minutes % 60} min';

  /// What is still missing before the customer can continue.
  List<String> get _missing => [
        if (_mode == _StartMode.none) 'Choose when to start: now or a later time',
        if (_mode == _StartMode.later && _start == null)
          'Pick the start date and time',
        if (_minutes < _minMinutes) 'Choose how long you want to rent',
        if (!_agreed) 'Agree to location sharing and automatic late charges',
      ];

  bool get _canContinue => _missing.isEmpty;

  void _showMissing() {
    showTopErrorAlert(context,
        title: "Can't continue yet", bullets: _missing);
  }

  Future<void> _pickStart() async {
    setState(() => _mode = _StartMode.later);
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _start ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start ?? now),
    );
    if (time == null) return;
    var picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isBefore(now)) picked = now;
    setState(() => _start = picked);
  }

  /// Opens C6 / C6b. The booking is saved there, when the customer confirms.
  Future<void> _continue() async {
    if (!_canContinue) {
      _showMissing();
      return;
    }
    final booked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentScreen(
          vehicle: widget.vehicle,
          start: _mode == _StartMode.now ? null : _start,
          durationMinutes: _minutes,
          total: _total,
        ),
      ),
    );
    if (booked == true && mounted) Navigator.of(context).pop(true);
  }

  Widget _label(String text) => Text.rich(
        TextSpan(
          style: inter(14, weight: FontWeight.w600),
          children: [
            TextSpan(text: text),
            TextSpan(
                text: ' *',
                style: inter(14,
                    weight: FontWeight.w600, color: AppColors.red)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    final graceLabel = '${_rules?.graceMinutes ?? 5} min';
    final lateLabel = _rules?.lateRateLabel ?? Api.lateFee;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          // ---- hero ----
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 300,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFCFF1EF), AppColors.bg],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(40, 70, 40, 60),
              child: Center(
                child: VehiclePhoto(
                    vehicle: v,
                    height: 170,
                    width: double.infinity,
                    radius: 24),
              ),
            ),
          ),
          // ---- sheet ----
          Positioned.fill(
            top: 250,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withValues(alpha: 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: FormScroll(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(v.name,
                                  style: inter(24, weight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(
                                  '${v.priceLabel} per 20 minutes · inside Kulai Park only',
                                  style: inter(13,
                                      weight: FontWeight.w500,
                                      color: AppColors.text2)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.greenSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(v.statusLabel,
                              style: inter(11.5,
                                  weight: FontWeight.w700,
                                  color: AppColors.green)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _spec(Icons.schedule_rounded, 'Grace', graceLabel,
                            AppColors.amber, AppColors.amberSoft),
                        const SizedBox(width: 10),
                        _spec(Icons.location_on_outlined, 'Pickup',
                            'At the shop', AppColors.teal, AppColors.tealSoft),
                        const SizedBox(width: 10),
                        _spec(Icons.payments_outlined, 'Late / 20 min',
                            lateLabel, AppColors.blue, AppColors.blueSoft),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ---- start time ----
                    _label('Start time'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _modeChip(
                              'Start now',
                              _mode == _StartMode.now,
                              () => setState(() {
                                    _mode = _StartMode.now;
                                    _start = null;
                                  })),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _modeChip('Choose a time',
                              _mode == _StartMode.later, _pickStart),
                        ),
                      ],
                    ),
                    if (_mode == _StartMode.later) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _pickStart,
                        child: Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: AppColors.bg,
                            borderRadius: BorderRadius.circular(16),
                            border:
                                Border.all(color: AppColors.border, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _start == null
                                      ? 'Pick date and time'
                                      : formatDateTime(_start!),
                                  style: inter(15,
                                      color: _start == null
                                          ? AppColors.hint
                                          : AppColors.ink),
                                ),
                              ),
                              const Icon(Icons.schedule,
                                  size: 20, color: AppColors.hint),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // ---- duration ----
                    _label('How long?'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final m in const [20, 40, 60, 120, 180]) ...[
                          Expanded(child: _durationChip(m)),
                          if (m != 180) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _stepButton(
                            '−',
                            _minutes > _minMinutes
                                ? () => setState(() => _minutes -= _step)
                                : null),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                _durationLabel,
                                textAlign: TextAlign.center,
                                style: inter(_minutes == 0 ? 15 : 19,
                                    weight: FontWeight.w800,
                                    color: _minutes == 0
                                        ? AppColors.hint
                                        : AppColors.ink),
                              ),
                              Text('Adjust by 20 minutes',
                                  style: inter(11.5,
                                      weight: FontWeight.w500,
                                      color: AppColors.text2)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        _stepButton(
                            '+',
                            _minutes < _maxMinutes
                                ? () => setState(() => _minutes += _step)
                                : null),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.amberSoft,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.timer_outlined,
                              size: 20, color: AppColors.amber),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Return more than ${_rules?.graceMinutes ?? 5} min late and ${_rules?.lateRateLabel ?? Api.lateFee} is charged automatically to your saved card every 20 min.',
                              style: inter(12.5,
                                  weight: FontWeight.w500,
                                  color: const Color(0xFF92400E)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppCheckRow(
                      value: _agreed,
                      onChanged: (x) => setState(() => _agreed = x),
                      text:
                          'I agree to location sharing during the rental and to automatic late charges.',
                    ),
                    const Spacer(),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total ($_blocks × 20 min)',
                              style: inter(14,
                                  weight: FontWeight.w500,
                                  color: AppColors.text2)),
                          Text('RM ${_total.toStringAsFixed(2)}',
                              style: inter(22,
                                  weight: FontWeight.w800,
                                  color: AppColors.teal)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Grey until everything is chosen; a tap on it says what is missing.
                    GestureDetector(
                      onTap: _canContinue ? null : _showMissing,
                      child: PrimaryButton(
                        label: 'Continue to payment',
                        onPressed: _canContinue ? _continue : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // ---- back button ----
          Positioned(
            left: 20,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Pressable(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: AppColors.softShadow,
                    ),
                    child: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 18, color: AppColors.ink),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _spec(
      IconData icon, String label, String value, Color fg, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(height: 6),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(11,
                    weight: FontWeight.w500, color: AppColors.text2)),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(13, weight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  /// Quick duration choice (sets the same minutes as the + / − buttons).
  Widget _durationChip(int minutes) {
    final selected = _minutes == minutes;
    final label = minutes < 60
        ? '$minutes min'
        : minutes % 60 == 0
            ? '${minutes ~/ 60} hr'
            : '${minutes ~/ 60} hr ${minutes % 60}';
    return GestureDetector(
      onTap: () => setState(() => _minutes = minutes),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: selected ? AppColors.buttonGradient : null,
          color: selected ? null : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? Colors.transparent : AppColors.divider,
              width: 1.5),
        ),
        child: Text(label,
            maxLines: 1,
            style: inter(12.5,
                weight: FontWeight.w700,
                color: selected ? Colors.white : AppColors.ink)),
      ),
    );
  }

  Widget _modeChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: selected ? AppColors.buttonGradient : null,
          color: selected ? null : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: selected ? Colors.transparent : AppColors.divider,
              width: 1.5),
        ),
        child: Text(label,
            style: inter(14,
                weight: FontWeight.w700,
                color: selected ? Colors.white : AppColors.ink)),
      ),
    );
  }

  Widget _stepButton(String symbol, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.tealSoft,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(symbol,
              style: inter(22, weight: FontWeight.w700, color: AppColors.teal)),
        ),
      ),
    );
  }
}
