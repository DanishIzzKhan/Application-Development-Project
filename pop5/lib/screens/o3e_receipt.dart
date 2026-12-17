import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../models/customer.dart';
import '../models/receipt.dart';
import '../models/rental.dart';
import '../services/owner_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/rental_widgets.dart';

/// Receipt (ADP-172) — opened from Rental history, and from a past rental
/// on Customer details. Shows one rental in full: codes, times, every
/// payment (with the HitPay reference for online payments), any waived
/// late charge, and the vehicle condition. Download / Share makes the
/// same PDF receipt the customer gets after paying (ReceiptPdf).
class ReceiptScreen extends StatefulWidget {
  final String rentalId; // rentals.id, e.g. RNT-1042
  const ReceiptScreen({super.key, required this.rentalId});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  RentalReceipt? _receipt;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final r = await OwnerApi.fetchReceipt(widget.rentalId);
      if (mounted) setState(() => _receipt = r);
    } catch (e) {
      debugPrint('Receipt: could not load. $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _copy(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    showTopNotice(context, title: '$label copied', type: NoticeType.success);
  }

  @override
  Widget build(BuildContext context) {
    final rc = _receipt;
    if (rc == null) {
      return Scaffold(
        appBar: const AppHeader(title: 'Rental details'),
        body: Center(
          child: _failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("Couldn't load the rental",
                        style: inter(15, weight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Check your internet connection.',
                        style: inter(13, color: AppColors.text2)),
                    const SizedBox(height: 12),
                    SmallButton(label: 'Try again', onPressed: _load),
                  ],
                )
              : const CircularProgressIndicator(color: AppColors.dark),
        ),
      );
    }

    final r = rc.rental;
    return Scaffold(
      appBar: const AppHeader(title: 'Rental details'),
      body: RefreshIndicator(
        color: AppColors.dark,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // ---- Who and what ----
            OutlinedCard(
              strong: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(r.vehicleName,
                            style: inter(18, weight: FontWeight.w700)),
                      ),
                      RentalBadge(rentalStatusLabel(r.status),
                          filled: r.status == 'completed'),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${r.customerName.replaceFirst('Walk-in: ', '')} · '
                    '${r.isWalkIn ? 'Walk-in' : 'App customer'}',
                    style: inter(14, color: AppColors.text2),
                  ),
                  if (r.isWalkIn && r.walkInPhone != null)
                    Text(r.walkInPhone!,
                        style: inter(14, color: AppColors.text2)),
                  const Divider(
                      color: AppColors.divider, thickness: 1.5, height: 20),
                  _copyLine('Booking code', r.bookingCode),
                  _copyLine('Rental ID', r.id),
                  if (rc.hitpayRef != null)
                    _copyLine('HitPay reference', rc.hitpayRef!),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ---- Times ----
            const SectionTitle('Time'),
            const SizedBox(height: 6),
            _line('Date', formatDate(r.scheduledStart)),
            _line('Booked',
                '${formatClock(r.scheduledStart)} – ${formatClock(r.scheduledEnd)} · ${r.durationLabel}'),
            if (rc.startedAt != null)
              _line('Handed over', formatClock(rc.startedAt!)),
            if (rc.returnedAt != null) _line('Returned', _returnedText(rc)),
            const SizedBox(height: 16),

            // ---- Payments ----
            const SectionTitle('Payments'),
            const SizedBox(height: 8),
            if (rc.payments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No payment recorded',
                    style: inter(14, color: AppColors.hint)),
              )
            else
              OutlinedCard(
                child: Column(
                  children: [
                    for (var i = 0; i < rc.payments.length; i++) ...[
                      if (i > 0)
                        const Divider(
                            color: AppColors.divider,
                            thickness: 1.5,
                            height: 16),
                      _PaymentRow(payment: rc.payments[i]),
                    ],
                  ],
                ),
              ),
            if (rc.lateWaived > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Late charge of ${formatRM(rc.lateWaived)} waived by the shop',
                style: inter(13, color: AppColors.text2),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child: Text('Total paid',
                        style: inter(16, weight: FontWeight.w700))),
                Text(formatRM(rc.totalPaid),
                    style: inter(18, weight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 16),

            // ---- Condition ----
            if (rc.pickupCondition != null || rc.returnCondition != null) ...[
              const SectionTitle('Vehicle condition'),
              const SizedBox(height: 6),
              if (rc.pickupCondition != null)
                _line('At handover', rc.pickupCondition!),
              if (rc.returnCondition != null)
                _line('At return', rc.returnCondition!),
              if (rc.returnNote != null) _line('Issue', rc.returnNote!),
              const SizedBox(height: 16),
            ],

            // ---- Same PDF receipt as the customer's ----
            ReceiptPdfButtons(rentalId: r.id, bookingCode: r.bookingCode),
          ],
        ),
      ),
    );
  }

  /// "4:12 pm · on time" or "4:40 pm · 35 min late (2 late blocks)".
  String _returnedText(RentalReceipt rc) {
    final at = formatClock(rc.returnedAt!);
    final late = rc.minutesLate;
    if (late == 0) return '$at · on time';
    final blocks = rc.lateBlocks;
    if (blocks == 0) return '$at · $late min late (grace)';
    return '$at · $late min late ($blocks late block${blocks == 1 ? '' : 's'})';
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: inter(14, color: AppColors.text2)),
          ),
          Expanded(
            child: Text(value, style: inter(14, weight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  /// A line with a Copy button (booking code, rental ID, HitPay reference).
  Widget _copyLine(String label, String value) {
    return Row(
      children: [
        Expanded(child: _line(label, value)),
        IconButton(
          tooltip: 'Copy',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.copy, size: 18, color: AppColors.text2),
          onPressed: () => _copy(label, value),
        ),
      ],
    );
  }
}

/// Download / Share buttons for the receipt PDF: the same PDF the customer
/// gets after paying (ReceiptPdf). Used on the receipt screen and on
/// Rental completed (walk-ins, ADP-175).
/// Download = print / "Save as PDF" screen. Share = share sheet
/// (e.g. send it to a walk-in customer on WhatsApp).
class ReceiptPdfButtons extends StatefulWidget {
  final String rentalId;
  final String bookingCode; // used in the file name
  const ReceiptPdfButtons(
      {super.key, required this.rentalId, required this.bookingCode});

  @override
  State<ReceiptPdfButtons> createState() => _ReceiptPdfButtonsState();
}

class _ReceiptPdfButtonsState extends State<ReceiptPdfButtons> {
  bool _exporting = false; // making the PDF: buttons grey

  Future<void> _export({required bool share}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await OwnerApi.receiptPdf(widget.rentalId);
      final name = 'ISYGEAR-receipt-${widget.bookingCode}.pdf';
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: name);
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
      }
    } catch (e) {
      debugPrint('Receipt PDF failed: $e');
      if (mounted) {
        showTopNotice(context,
            title: "Couldn't make the receipt PDF",
            lines: ['Check your internet connection and try again.'],
            type: NoticeType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _button(Icons.download_outlined, 'Download receipt',
              () => _export(share: false)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _button(Icons.ios_share, 'Share', () => _export(share: true)),
        ),
      ],
    );
  }

  Widget _button(IconData icon, String label, VoidCallback onTap) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: _exporting ? null : onTap,
        icon: Icon(icon, color: AppColors.dark),
        label: Text(label, style: inter(15, weight: FontWeight.w600)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.dark, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}

/// One payment: what it was for, method and time, amount and badge.
class _PaymentRow extends StatelessWidget {
  final ReceiptPayment payment;
  const _PaymentRow({required this.payment});

  @override
  Widget build(BuildContext context) {
    final p = payment;
    final when =
        p.at == null ? '' : ' · ${formatDate(p.at!)}, ${formatClock(p.at!)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.label, style: inter(15, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('${p.methodLabel}$when',
                  style: inter(12, color: AppColors.text2)),
              if (p.status == 'failed' && p.failureReason != null)
                Text(p.failureReason!, style: inter(12, color: errorRed)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${p.isRefund ? '− ' : ''}${formatRM(p.amount)}',
              style: inter(15, weight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            RentalBadge(p.badge, filled: p.isPaid),
          ],
        ),
      ],
    );
  }
}
