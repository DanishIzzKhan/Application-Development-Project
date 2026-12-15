import 'rental.dart';

/// One row of the `payments` table, as shown on the receipt.
class ReceiptPayment {
  final String type; // 'upfront' | 'late_block'
  final double amount;
  final String? method; // 'Cash' | 'TnG' | 'Bank QR' | 'Card' | online method
  final String status; // 'completed' | 'pending' | 'failed' | 'refunded'
  final bool isAuto; // charged automatically (not at the counter)
  final String? gatewayRef; // HitPay payment id (online payments only)
  final String? failureReason;
  final DateTime? at; // paid_at, or created_at if not paid

  const ReceiptPayment({
    required this.type,
    required this.amount,
    required this.status,
    this.method,
    this.isAuto = false,
    this.gatewayRef,
    this.failureReason,
    this.at,
  });

  bool get isLate => type == 'late_block';
  bool get isPaid => status == 'completed';
  bool get isRefund => status == 'refunded';
  bool get paidOnline => gatewayRef != null;

  /// "Rental", "Late charge", "Late charge refund".
  String get label {
    if (isRefund) return 'Late charge refund';
    return isLate ? 'Late charge' : 'Rental';
  }

  /// "Cash", "Touch ’n Go", "Online (HitPay)" ...
  String get methodLabel {
    if (paidOnline) return 'Online (HitPay)';
    return switch (method) {
      'TnG' => 'Touch ’n Go',
      null || '' => '-',
      _ => method!,
    };
  }

  /// Badge: PAID / PENDING / FAILED / REFUNDED.
  String get badge => switch (status) {
        'completed' => 'PAID',
        'refunded' => 'REFUNDED',
        'failed' => 'FAILED',
        _ => 'PENDING',
      };
}

/// Everything on one receipt (ADP-172): the booking, its payments,
/// and the vehicle condition at handover and at return.
class RentalReceipt {
  final OwnerRental rental;
  final DateTime? startedAt; // rentals.actual_start_time
  final DateTime? returnedAt; // rentals.actual_end_time
  final int graceMinutes; // rentals.grace_minutes_at_booking
  final List<ReceiptPayment> payments;
  final String? pickupCondition; // 'Good' | 'Minor issue' | 'Damaged'
  final String? returnCondition;
  final String? returnNote; // what the owner wrote about the issue

  const RentalReceipt({
    required this.rental,
    required this.payments,
    this.startedAt,
    this.returnedAt,
    this.graceMinutes = OwnerRental.graceMinutes,
    this.pickupCondition,
    this.returnCondition,
    this.returnNote,
  });

  /// Money received: paid rows minus refunds.
  double get totalPaid {
    var sum = 0.0;
    for (final p in payments) {
      if (p.isPaid) sum += p.amount;
      if (p.isRefund) sum -= p.amount;
    }
    return sum;
  }

  /// Minutes returned after the booked end time (0 if on time / not back).
  int get minutesLate {
    final back = returnedAt;
    if (back == null) return 0;
    final m = back.difference(rental.scheduledEnd).inMinutes;
    return m > 0 ? m : 0;
  }

  /// Late blocks by the shop's rule (5-minute grace, then every started
  /// 20 minutes), and what they cost at the price locked in at start.
  int get lateBlocks {
    final m = minutesLate;
    if (m <= graceMinutes) return 0;
    return ((m - graceMinutes) / OwnerRental.blockMinutes).ceil();
  }

  double get lateDue => lateBlocks * rental.lateRatePerBlock;

  /// Late charge really received (late payments minus late refunds).
  double get lateCollected {
    var sum = 0.0;
    for (final p in payments.where((p) => p.isLate)) {
      if (p.isPaid) sum += p.amount;
      if (p.isRefund) sum -= p.amount;
    }
    return sum;
  }

  /// Late charge the owner chose not to collect ("Waive" on End rental).
  /// Only for finished rentals.
  double get lateWaived {
    if (rental.status != 'completed') return 0;
    final w = lateDue - lateCollected;
    return w > 0.009 ? w : 0;
  }

  /// HitPay reference of the online payment, if the customer paid online.
  String? get hitpayRef {
    for (final p in payments) {
      if (p.gatewayRef != null) return p.gatewayRef;
    }
    return null;
  }
}
