import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/receipt_pdf.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// C8 Receipt. Also used for a booking that is still waiting for payment
/// (opened from C7): it then says "Awaiting payment" and shows the total due.
class ReceiptScreen extends StatefulWidget {
  final String bookingId;
  const ReceiptScreen({super.key, required this.bookingId});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  bool _loading = true;
  bool _exporting = false;
  ReceiptData? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchReceipt();
  }

  Future<void> _fetchReceipt() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = Supabase.instance.client;
      final row = await client
          .from('rentals')
          .select('*, vehicles(*)')
          .eq('id', widget.bookingId)
          .single();

      // Payments (customers can read their own). If this fails the receipt
      // still shows, using the booking total.
      var pays = <Map<String, dynamic>>[];
      try {
        final rows = await client
            .from('payments')
            .select('amount, payment_type, payment_method, status')
            .eq('rental_id', widget.bookingId);
        pays = rows.map((e) => Map<String, dynamic>.from(e)).toList();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _data = ReceiptData.fromRows(Map<String, dynamic>.from(row), pays);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// Download = system print / "Save as PDF" screen. Share = share sheet.
  Future<void> _export({required bool share}) async {
    final d = _data;
    if (d == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await ReceiptPdf.build(d);
      final name = 'ISYGEAR-receipt-${d.reference}.pdf';
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: name);
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
      }
    } catch (e) {
      if (mounted) showToast(context, 'Could not create the receipt: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  IconData _icon(ReceiptData d) {
    if (d.isPending) return Icons.hourglass_top_outlined;
    if (d.isCancelled) return Icons.cancel_outlined;
    return Icons.receipt_long;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(title: 'Receipt'),
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.dark))
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Could not load receipt.\n$_error',
                              textAlign: TextAlign.center,
                              style: inter(14, color: AppColors.text2)),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: _fetchReceipt,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _content(_data!),
      ),
    );
  }

  Widget _content(ReceiptData d) {
    Widget row(String left, String right, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(left, style: inter(14, color: AppColors.text2)),
              const SizedBox(width: 12),
              Flexible(
                child: Text(right,
                    textAlign: TextAlign.right,
                    style: inter(bold ? 16 : 14,
                        weight: bold ? FontWeight.w700 : FontWeight.w600)),
              ),
            ],
          ),
        );

    return FormScroll(
      padding: const EdgeInsets.all(24),
      children: [
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.divider, width: 1.5),
          ),
          child: Column(
            children: [
              Icon(_icon(d), size: 48, color: AppColors.dark),
              const SizedBox(height: 12),
              Text(d.title, style: inter(18, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              // Selectable: the customer can copy it when asking the shop for help.
              SelectableText('Booking ref: ${d.reference}',
                  style: inter(13, color: AppColors.text2)),
              const Divider(height: 32, thickness: 1.5),
              row('Vehicle', d.vehicleName),
              row('Duration', d.durationLabel),
              if (d.start != null) row('Start time', formatDateTime(d.start!)),
              if (d.end != null) row('End time', formatDateTime(d.end!)),
              if (d.returnedAt != null)
                row('Returned at', formatDateTime(d.returnedAt!)),
              const Divider(height: 32, thickness: 1.5),
              row('Rental', d.rm(d.isPending ? d.totalBooked : d.rentalAmount)),
              if (d.lateAmount > 0) row('Late charge', d.rm(d.lateAmount)),
              if (d.refundedAmount > 0)
                row('Refunded', '- ${d.rm(d.refundedAmount)}'),
              if (d.methodLabel != null) row('Payment method', d.methodLabel!),
              const Divider(height: 24, thickness: 1.5),
              row(d.isPending ? 'Total due' : 'Total paid',
                  d.rm(d.isPending ? d.totalBooked : d.totalPaid),
                  bold: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _exportButton(
                  Icons.download_outlined, 'Download', () => _export(share: false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _exportButton(
                  Icons.ios_share, 'Share', () => _export(share: true)),
            ),
          ],
        ),
        const Spacer(),
        PrimaryButton(
          label: d.isPending ? 'Back to payment' : 'Done / Back to Home',
          onPressed: () {
            if (d.isPending) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _exportButton(IconData icon, String label, VoidCallback onTap) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: _exporting ? null : onTap,
        icon: _exporting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.dark))
            : Icon(icon, size: 18, color: AppColors.ink),
        label: Text(label,
            style: inter(14, weight: FontWeight.w600, color: AppColors.ink)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.border, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }
}