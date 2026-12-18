import 'dart:async';

import 'package:flutter/material.dart';

import '../models/active_rental.dart';
import '../services/hitpay_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';

/// C9d Pay late charge. Opened from the banner on the home screen when the owner
/// added a late charge to the customer's account ("Pay later").
/// Pays through HitPay (same as booking payment). Pops true once it is paid.
class PayLateChargeScreen extends StatefulWidget {
  final String paymentId; // payments.id (payment_type 'late_block', status 'pending')
  final String vehicle; // shown as the title
  final double amount;

  const PayLateChargeScreen({
    super.key,
    required this.paymentId,
    required this.vehicle,
    required this.amount,
  });

  @override
  State<PayLateChargeScreen> createState() => _PayLateChargeScreenState();
}

class _PayLateChargeScreenState extends State<PayLateChargeScreen> {
  bool _busy = false;
  bool _waiting = false; // HitPay page opened, waiting for confirmation
  bool _paid = false;
  String? _url;
  Timer? _timer;
  bool _checking = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      final url = _url ?? await HitpayApi.createLatePayment(widget.paymentId);
      _url = url;
      await HitpayApi.openCheckout(url);
      if (!mounted) return;
      setState(() => _waiting = true);
      _startPolling();
    } catch (e) {
      if (mounted) {
        showToast(context, friendlyError(e, 'Could not open the payment page'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 4), (t) async {
      if (_checking) return;
      _checking = true;
      try {
        final ok = await HitpayApi.checkLatePayment(widget.paymentId);
        if (ok && mounted) {
          t.cancel();
          setState(() {
            _paid = true;
            _waiting = false;
          });
        }
      } catch (_) {
        // try again on the next tick
      } finally {
        _checking = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final due = rmOrX(widget.amount);
    return Scaffold(
        appBar: const AppHeader(title: 'Pay late charge'),
        body: SafeArea(
          child: FormScroll(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _paid ? AppColors.greenSoft : AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Icon(
                        _paid
                            ? Icons.check_circle_rounded
                            : Icons.warning_amber_rounded,
                        color: _paid ? AppColors.green : AppColors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _paid
                            ? 'Paid. Thank you! You can book again.'
                            : 'Your rental was returned late. Please pay the late charge to book again.',
                        style: inter(14, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: AppColors.softShadow,
                ),
                child: Column(
                  children: [
                    Text(widget.vehicle,
                        style: inter(14, color: AppColors.text2)),
                    const SizedBox(height: 6),
                    Text('Late charge',
                        style: inter(13, color: AppColors.text2)),
                    const SizedBox(height: 4),
                    Text(due, style: inter(34, weight: FontWeight.w800)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_waiting)
                Text(
                  'Finish the payment on the HitPay page. This screen updates by itself when it is confirmed.',
                  textAlign: TextAlign.center,
                  style: inter(13, color: AppColors.text2),
                )
              else if (!_paid)
                Text(
                  'You can also pay this in cash at the shop counter. The owner will confirm it.',
                  textAlign: TextAlign.center,
                  style: inter(13, color: AppColors.text2),
                ),
              const Spacer(),
              const SizedBox(height: 14),
              if (_paid)
                PrimaryButton(
                    label: 'Done', onPressed: () => Navigator.of(context).pop(true))
              else
                PrimaryButton(
                  label: _waiting ? 'Open the payment page again' : 'Pay $due online',
                  loading: _busy,
                  onPressed: _pay,
                ),
            ],
          ),
        ),
    );
  }
}
