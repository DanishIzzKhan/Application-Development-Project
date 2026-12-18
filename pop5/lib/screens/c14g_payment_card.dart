import 'dart:async';

import 'package:flutter/material.dart';

import '../services/customer_api.dart';
import '../services/hitpay_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';

/// Set to false to let customers book without a saved card (late charges then
/// use "Pay later" in the app instead of an automatic charge).
const bool kRequireSavedCard = false;

/// C14g Payment card. Opened from Settings, and from the booking screen when no
/// card is saved yet. The card is entered on the secure HitPay page, never in the app.
/// Pops true when a card is saved.
class PaymentCardScreen extends StatefulWidget {
  /// True when opened from the booking screen: explains why a card is needed.
  final bool fromBooking;
  const PaymentCardScreen({super.key, this.fromBooking = false});

  @override
  State<PaymentCardScreen> createState() => _PaymentCardScreenState();
}

class _PaymentCardScreenState extends State<PaymentCardScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _waiting = false; // HitPay page opened, waiting for the card
  SavedCard? _card;
  Timer? _timer;
  bool _checking = false;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final c = await CustomerApi.fetchSavedCard();
    if (!mounted) return;
    setState(() {
      _card = c;
      _loading = false;
    });
  }

  Future<void> _addCard() async {
    setState(() => _busy = true);
    try {
      final url = await HitpayApi.startSaveCard();
      await HitpayApi.openCheckout(url);
      if (!mounted) return;
      setState(() {
        _waiting = true;
        _tries = 0;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
    } catch (e) {
      if (mounted) {
        showToast(context, friendlyError(e, 'Could not open the card page'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _poll() async {
    if (_checking || !mounted) return;
    _checking = true;
    try {
      _tries++;
      final res = await HitpayApi.checkSavedCard();
      if (!mounted) return;
      if (res != null && res.isNew) {
        _timer?.cancel();
        setState(() {
          _waiting = false;
          _card = SavedCard(res.brand, res.last4);
        });
        showToast(context, 'Card saved.');
        if (widget.fromBooking) Navigator.of(context).pop(true);
      } else if (_tries >= 90) {
        _timer?.cancel(); // about 6 minutes
        setState(() => _waiting = false);
      }
    } catch (_) {
      // Network blip: try again on the next tick.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(title: 'Payment card'),
      body: SafeArea(
        child: _loading
            ? const BikeLoading()
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: AppColors.softShadow,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: _card == null
                                ? AppColors.amberSoft
                                : AppColors.greenSoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.credit_card,
                            color: _card == null
                                ? AppColors.amber
                                : AppColors.green,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_card?.label ?? 'No card saved',
                                  style: inter(16, weight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                _card == null
                                    ? 'Add a card to pay late charges automatically'
                                    : 'Used for late charges only',
                                style: inter(12, color: AppColors.text2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.fromBooking
                        ? 'Save a card to pay late charges automatically. You are only charged if you return the vehicle late, '
                            'after the grace period. Without a card, a late charge is added to your account and you pay it in the app.'
                        : 'If you return a vehicle late, the extra charge is taken from this card when the '
                            'owner ends your rental. If the card is declined, you can pay in the app instead.',
                    style: inter(13, color: AppColors.text2)
                        .copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your card number is entered on the secure HitPay page. ISYGEAR never sees or stores it.',
                    style: inter(12, color: AppColors.hint)
                        .copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  if (_waiting) ...[
                    Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.dark),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('Waiting for the card to be saved…',
                              style: inter(13, color: AppColors.text2)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () async {
                        await _poll();
                      },
                      child: const Text('I have added the card'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  PrimaryButton(
                    label: _card == null ? 'Add a card' : 'Replace card',
                    loading: _busy,
                    onPressed: _busy ? null : _addCard,
                  ),
                  if (widget.fromBooking && !kRequireSavedCard) ...[
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text('Not now',
                          style: inter(14, color: AppColors.text2)),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
