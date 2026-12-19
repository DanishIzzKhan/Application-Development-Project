import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// One row in the owner's customer list.
class CustomerListItem {
  final String id;
  final String username;
  final String? fullName;
  final String? email;
  final String? phone;
  final DateTime? since;

  const CustomerListItem({
    required this.id,
    required this.username,
    this.fullName,
    this.email,
    this.phone,
    this.since,
  });

  String get title => (fullName != null && fullName!.isNotEmpty)
      ? fullName!
      : username;

  factory CustomerListItem.fromMap(Map<String, dynamic> m) => CustomerListItem(
        id: m['id'].toString(),
        username: (m['username'] ?? '').toString(),
        fullName: m['full_name'] as String?,
        email: m['email'] as String?,
        phone: m['phone'] as String?,
        since: m['created_at'] == null
            ? null
            : DateTime.tryParse(m['created_at'].toString())?.toLocal(),
      );
}

class CustomerRentalRow {
  final String id;
  final String bookingCode;
  final String vehicle;
  final DateTime start;
  final String status;
  final double total;
  const CustomerRentalRow({
    required this.id,
    required this.bookingCode,
    required this.vehicle,
    required this.start,
    required this.status,
    required this.total,
  });
}

class CustomerPaymentRow {
  final String id;
  final String rentalId;
  final String type;
  final String? method;
  final String status;
  final double amount;
  final String? receiptNo;
  final DateTime? when;
  const CustomerPaymentRow({
    required this.id,
    required this.rentalId,
    required this.type,
    required this.method,
    required this.status,
    required this.amount,
    required this.receiptNo,
    required this.when,
  });

  String get typeLabel => switch (type) {
        'upfront' => 'Rental payment',
        'extension' => 'Extension',
        'late_block' || 'late' || 'late_charge' || 'late_fee' => 'Late charge',
        'refund' => 'Refund',
        _ => type,
      };
}

/// Everything the owner sees on a customer's account page.
class CustomerAccount {
  final CustomerListItem info;
  final String? icFrontPath;
  final String? icBackPath;
  final String? cardLabel; // e.g. "Visa •••• 4242"
  final List<CustomerRentalRow> rentals;
  final List<CustomerPaymentRow> payments;

  const CustomerAccount({
    required this.info,
    required this.icFrontPath,
    required this.icBackPath,
    required this.cardLabel,
    required this.rentals,
    required this.payments,
  });

  bool get hasIc => icFrontPath != null || icBackPath != null;

  double get totalPaid => payments
      .where((p) => p.status == 'completed' && p.type != 'refund')
      .fold(0.0, (a, p) => a + p.amount);

  double get unpaidLate => payments
      .where((p) => p.status == 'pending' && p.typeLabel == 'Late charge')
      .fold(0.0, (a, p) => a + p.amount);
}

/// Owner-only customer tools (O17). Reads use the owner's RLS access;
/// deleting goes through the owner-delete-customer Edge Function.
class OwnerCustomersApi {
  OwnerCustomersApi._();

  static final _db = Supabase.instance.client;

  /// Customers matching [query] (name, username, email or phone). Newest first.
  static Future<List<CustomerListItem>> search(String query) async {
    var q = _db
        .from('users')
        .select('id, username, full_name, email, phone, created_at')
        .eq('role', 'customer')
        .not('email', 'ilike', '%@deleted.invalid');

    // Strip characters that would break the filter syntax.
    final clean = query.trim().replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();
    if (clean.isNotEmpty) {
      q = q.or('username.ilike.%$clean%,full_name.ilike.%$clean%,'
          'email.ilike.%$clean%,phone.ilike.%$clean%');
    }
    final rows = await q.order('created_at', ascending: false).limit(60);
    return [
      for (final r in rows) CustomerListItem.fromMap(Map<String, dynamic>.from(r))
    ];
  }

  static Future<CustomerAccount> fetchAccount(String id) async {
    final u = Map<String, dynamic>.from(
        await _db.from('users').select().eq('id', id).single());

    final rentalRows = await _db
        .from('rentals')
        .select('id, booking_code, status, scheduled_start_time, total_amount, '
            'vehicles(id, type, display_name)')
        .eq('customer_id', id)
        .order('scheduled_start_time', ascending: false)
        .limit(100);

    final rentals = <CustomerRentalRow>[];
    for (final raw in rentalRows) {
      final r = Map<String, dynamic>.from(raw as Map);
      final v = r['vehicles'] as Map?;
      rentals.add(CustomerRentalRow(
        id: r['id'].toString(),
        bookingCode: (r['booking_code'] ?? '').toString(),
        vehicle: v == null ? 'Vehicle' : _vehicleTitle(v),
        start: DateTime.parse(r['scheduled_start_time'].toString()).toLocal(),
        status: (r['status'] ?? '').toString(),
        total: double.tryParse('${r['total_amount']}') ?? 0,
      ));
    }

    final payments = <CustomerPaymentRow>[];
    if (rentals.isNotEmpty) {
      final payRows = await _db
          .from('payments')
          .select('id, rental_id, amount, payment_method, payment_type, '
              'status, receipt_no, paid_at, created_at')
          .inFilter('rental_id', [for (final r in rentals) r.id])
          .order('created_at', ascending: false)
          .limit(200);
      for (final raw in payRows) {
        final p = Map<String, dynamic>.from(raw as Map);
        final ts = (p['paid_at'] ?? p['created_at'])?.toString();
        payments.add(CustomerPaymentRow(
          id: p['id'].toString(),
          rentalId: p['rental_id'].toString(),
          type: (p['payment_type'] ?? '').toString(),
          method: p['payment_method'] as String?,
          status: (p['status'] ?? '').toString(),
          amount: double.tryParse('${p['amount']}') ?? 0,
          receiptNo: p['receipt_no'] as String?,
          when: ts == null ? null : DateTime.tryParse(ts)?.toLocal(),
        ));
      }
    }

    String? card;
    try {
      final c = await _db
          .from('saved_cards')
          .select('brand, last4')
          .eq('user_id', id)
          .maybeSingle();
      final last4 = c?['last4']?.toString() ?? '';
      if (last4.isNotEmpty) {
        final b = (c?['brand'] ?? '').toString();
        final brand = b.isEmpty ? 'Card' : b[0].toUpperCase() + b.substring(1);
        card = '$brand •••• $last4';
      }
    } catch (_) {
      // The saved-cards table may not exist yet: just show "no card".
    }

    return CustomerAccount(
      info: CustomerListItem.fromMap(u),
      icFrontPath: u['ic_front_path'] as String?,
      icBackPath: u['ic_back_path'] as String?,
      cardLabel: card,
      rentals: rentals,
      payments: payments,
    );
  }

  /// Records the view in ic_access_log, then downloads the IC photos.
  static Future<({Uint8List? front, Uint8List? back})> openIc(
      CustomerAccount a) async {
    await _db.from('ic_access_log').insert({'customer_id': a.info.id});
    Future<Uint8List?> get(String? path) async => path == null
        ? null
        : _db.storage.from('ic-documents').download(path);
    return (front: await get(a.icFrontPath), back: await get(a.icBackPath));
  }

  /// mode: 'anonymize' (erase personal data, keep records) or 'delete' (erase everything).
  /// Throws a String with a readable reason when the server refuses.
  static Future<void> deleteCustomer(String id, String mode) async {
    try {
      await _db.functions
          .invoke('owner-delete-customer', body: {'customer_id': id, 'mode': mode});
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['error'] is String) throw d['error'] as String;
      throw 'The server could not delete this customer.';
    }
  }

  static String _vehicleTitle(Map v) {
    final custom = '${v['display_name'] ?? ''}'.trim();
    if (custom.isNotEmpty) return custom;
    final id = '${v['id']}';
    final type = '${v['type']}';
    return id.toLowerCase().startsWith(type.toLowerCase()) ? id : '$type $id';
  }
}
