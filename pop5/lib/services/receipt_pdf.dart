import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../widgets/common.dart' show formatDateTime;

/// Everything the receipt screen (C8) and the PDF show.
/// Built from the `rentals` row and its `payments` rows.
class ReceiptData {
  final String reference; // booking code, e.g. 3F9A21BC
  final String bookingId;
  final String vehicleName;
  final String status;
  final DateTime? start;
  final DateTime? end;
  final DateTime? returnedAt;
  final int durationMins;
  final double totalBooked; // rentals.total_amount
  final double rentalAmount; // paid upfront
  final double lateAmount; // paid late charges / extras
  final double refundedAmount;
  final String? paymentMethod;

  const ReceiptData({
    required this.reference,
    required this.bookingId,
    required this.vehicleName,
    required this.status,
    required this.start,
    required this.end,
    required this.returnedAt,
    required this.durationMins,
    required this.totalBooked,
    required this.rentalAmount,
    required this.lateAmount,
    required this.refundedAmount,
    required this.paymentMethod,
  });

  bool get isPending => status == 'pending_payment';
  bool get isCancelled => status == 'cancelled' || status == 'expired';

  double get totalPaid =>
      math.max(0.0, rentalAmount + lateAmount - refundedAmount);

  String get title => switch (status) {
        'pending_payment' => 'Awaiting payment',
        'cancelled' => 'Booking cancelled',
        'expired' => 'Booking expired',
        _ => 'Payment successful',
      };

  String? get methodLabel => switch (paymentMethod) {
        null => null,
        'TnG' => "Touch 'n Go",
        final m => m,
      };

  String rm(double v) => 'RM ${v.toStringAsFixed(2)}';

  String get durationLabel {
    final h = durationMins ~/ 60;
    final m = durationMins % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '$h hr' : '$h hr $m min';
  }

  factory ReceiptData.fromRows(
      Map<String, dynamic> r, List<Map<String, dynamic>> pays) {
    DateTime? t(Object? s) =>
        s == null ? null : DateTime.tryParse('$s')?.toLocal();

    final v = r['vehicles'] as Map?;
    String vehicleName = 'Vehicle';
    if (v != null) {
      final id = '${v['id']}';
      final type = '${v['type']}';
      vehicleName =
          id.toLowerCase().startsWith(type.toLowerCase()) ? id : '$type $id';
    }

    final total = ((r['total_amount'] ?? 0) as num).toDouble();
    final status = '${r['status']}';

    var rental = 0.0, late = 0.0, refunded = 0.0;
    String? method;
    for (final p in pays) {
      final amt = ((p['amount'] ?? 0) as num).toDouble();
      final st = '${p['status']}';
      final type = '${p['payment_type']}';
      if (st == 'completed') {
        if (type == 'upfront') {
          rental += amt;
          method ??= p['payment_method']?.toString();
        } else {
          late += amt;
        }
      } else if (st == 'refunded') {
        refunded += amt;
      }
    }
    // No payment rows (older bookings): once paid, the booking total was paid.
    if (rental + late == 0 &&
        status != 'pending_payment' &&
        status != 'cancelled' &&
        status != 'expired') {
      rental = total;
    }

    final code = '${r['booking_code'] ?? ''}'.toUpperCase();
    return ReceiptData(
      reference: code.isEmpty ? '${r['id']}' : code,
      bookingId: '${r['id']}',
      vehicleName: vehicleName,
      status: status,
      start: t(r['scheduled_start_time']),
      end: t(r['scheduled_end_time']),
      returnedAt: status == 'completed' ? t(r['actual_end_time']) : null,
      durationMins: (((r['blocks_booked'] ?? 0) as num).toInt()) * 20,
      totalBooked: total,
      rentalAmount: rental,
      lateAmount: late,
      refundedAmount: refunded,
      paymentMethod: method,
    );
  }
}

/// Builds the receipt as a PDF (for Download / Share on C8).
class ReceiptPdf {
  static Future<Uint8List> build(ReceiptData d) async {
    final doc = pw.Document();

    pw.Widget row(String l, String v, {bool bold = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(l,
                  style: const pw.TextStyle(
                      fontSize: 11, color: PdfColors.grey700)),
              pw.Text(v,
                  style: pw.TextStyle(
                      fontSize: bold ? 13 : 11,
                      fontWeight:
                          bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            ],
          ),
        );

    final rows = <pw.Widget>[
      row('Vehicle', d.vehicleName),
      row('Duration', d.durationLabel),
      if (d.start != null) row('Start time', formatDateTime(d.start!)),
      if (d.end != null) row('End time', formatDateTime(d.end!)),
      if (d.returnedAt != null)
        row('Returned at', formatDateTime(d.returnedAt!)),
      pw.Divider(color: PdfColors.grey400),
      row('Rental', d.rm(d.isPending ? d.totalBooked : d.rentalAmount)),
      if (d.lateAmount > 0) row('Late charge', d.rm(d.lateAmount)),
      if (d.refundedAmount > 0) row('Refunded', '- ${d.rm(d.refundedAmount)}'),
      if (d.methodLabel != null) row('Payment method', d.methodLabel!),
      pw.Divider(color: PdfColors.grey400),
      row(d.isPending ? 'Total due' : 'Total paid',
          d.rm(d.isPending ? d.totalBooked : d.totalPaid),
          bold: true),
    ];

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('ISYGEAR Rentals',
                style: pw.TextStyle(
                    fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.Text('Bicycle and scooter rental at Kulai Park',
                style: const pw.TextStyle(
                    fontSize: 10, color: PdfColors.grey700)),
            pw.SizedBox(height: 16),
            pw.Text(d.title,
                style: pw.TextStyle(
                    fontSize: 15, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            pw.Text('Booking ref: ${d.reference}',
                style: const pw.TextStyle(fontSize: 11)),
            pw.SizedBox(height: 14),
            ...rows,
            pw.SizedBox(height: 18),
            pw.Text(
                d.isPending
                    ? 'This is a booking summary. Payment is still pending.'
                    : 'Thank you for riding with ISYGEAR!',
                style: const pw.TextStyle(
                    fontSize: 10, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Text('Quote the booking ref if you need help from the shop.',
                style: const pw.TextStyle(
                    fontSize: 9, color: PdfColors.grey600)),
          ],
        ),
      ),
    );
    return doc.save();
  }
}