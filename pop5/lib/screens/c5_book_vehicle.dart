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
                    weight: FontWeight.w600, color: Colors.red.shade700)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    return Scaffold(
      appBar: AppHeader(title: 'Book ${v.name}'),
      body: SafeArea(
        child: FormScroll(
          children: [
            VehiclePhoto(vehicle: v, height: 120, width: double.infinity),
            const SizedBox(height: 12),
            Text(v.name, style: inter(18, weight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${v.priceLabel} per 20 minutes · inside Kulai Park only',
                style: inter(14, color: AppColors.text2)),
            const SizedBox(height: 12),

            // ---- start time ----
            _label('Start time'),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _modeChip('Start now', _mode == _StartMode.now,
                      () => setState(() {
                            _mode = _StartMode.now;
                            _start = null;
                          })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _modeChip(
                      'Choose a time', _mode == _StartMode.later, _pickStart),
                ),
              ],
            ),
            if (_mode == _StartMode.later) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: _pickStart,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border, width: 1.5),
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
            const SizedBox(height: 12),

            // ---- duration ----
            _label('How long?'),
            const SizedBox(height: 12),
            Row(
              children: [
                _stepButton(
                    '−',
                    _minutes > _minMinutes
                        ? () => setState(() => _minutes -= _step)
                        : null),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    _durationLabel,
                    textAlign: TextAlign.center,
                    style: inter(_minutes == 0 ? 16 : 20,
                        weight: FontWeight.w700,
                        color: _minutes == 0 ? AppColors.hint : AppColors.ink),
                  ),
                ),
                const SizedBox(width: 16),
                _stepButton(
                    '+',
                    _minutes < _maxMinutes
                        ? () => setState(() => _minutes += _step)
                        : null),
              ],
            ),
            const SizedBox(height: 6),
            Text('Tap + to add 20 minutes, − to remove 20 minutes',
                style: inter(12, color: AppColors.text2)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.divider, width: 1.5),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Return more than ${_rules?.graceMinutes ?? 5} min late and ${_rules?.lateRateLabel ?? Api.lateFee} is charged automatically to your saved card every 20 min.',
                      style: inter(13, color: AppColors.dark),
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
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(
                border: Border(
                    top: BorderSide(color: AppColors.divider, width: 1.5)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total ($_blocks × 20 min)',
                      style: inter(14, color: AppColors.text2)),
                  Text('RM ${_total.toStringAsFixed(2)}',
                      style: inter(18, weight: FontWeight.w700)),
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
    );
  }

  Widget _modeChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.dark : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: selected ? AppColors.dark : AppColors.border, width: 1.5),
        ),
        child: Text(label,
            style: inter(14,
                weight: FontWeight.w600,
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
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.dark, width: 1.5),
          ),
          child: Text(symbol, style: inter(22)),
        ),
      ),
    );
  }
}