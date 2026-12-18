import 'api.dart'; // global `supabase` client

/// Customer-side calls for C3 / C4 / C7 / C12 that are not in Api.
/// Kept in its own file so it never conflicts with edits to api.dart.
/// A late charge the owner added to the customer's account ("Pay later").
class PendingLateCharge {
  final String paymentId; // payments.id
  final String rentalId;
  final double amount;
  final String vehicle;
  const PendingLateCharge({
    required this.paymentId,
    required this.rentalId,
    required this.amount,
    required this.vehicle,
  });
}

/// The card the customer saved for automatic late charges (HitPay keeps the
/// card itself; we only know the brand and the last 4 digits).
class SavedCard {
  final String brand;
  final String last4;
  const SavedCard(this.brand, this.last4);
  String get label => '${brand.isEmpty ? 'Card' : brand} •••• $last4';
}

class CustomerApi {
  CustomerApi._();

  /// The customer's saved card, or null when none is saved yet.
  static Future<SavedCard?> fetchSavedCard() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return null;
    try {
      final row = await supabase
          .from('saved_cards')
          .select('brand, last4')
          .eq('user_id', uid)
          .maybeSingle();
      final last4 = row?['last4'];
      if (row == null || last4 == null || last4.toString().isEmpty) return null;
      final b = (row['brand'] ?? '').toString();
      return SavedCard(b.isEmpty ? '' : b[0].toUpperCase() + b.substring(1), last4.toString());
    } catch (_) {
      return null;
    }
  }

  /// Unpaid late charges of the signed-in customer (payments.status = 'pending',
  /// payment_type = 'late_block'). RLS only returns the customer's own rows.
  /// Returns an empty list on any error so the home screen still opens.
  static Future<List<PendingLateCharge>> fetchPendingLateCharges() async {
    try {
      final rows = await supabase
          .from('payments')
          .select(
              'id, rental_id, amount, rentals(id, vehicles(id, type, display_name))')
          .eq('payment_type', 'late_block')
          .eq('status', 'pending')
          .order('created_at');
      return [
        for (final r in rows)
          PendingLateCharge(
            paymentId: '${r['id']}',
            rentalId: '${r['rental_id']}',
            amount: double.tryParse('${r['amount']}') ?? 0,
            vehicle: _vehicleLabel((r['rentals'] as Map?)?['vehicles'] as Map?),
          ),
      ];
    } catch (_) {
      return [];
    }
  }

  static String _vehicleLabel(Map? v) {
    if (v == null) return 'your rental';
    final custom = '${v['display_name'] ?? ''}'.trim();
    return custom.isNotEmpty ? custom : '${v['type']} ${v['id']}';
  }

  static const _fallbackTypes = ['Bicycle', 'Scooter'];
  static const _typeOrder = ['Bicycle', 'Scooter'];

  /// Vehicle types that really exist in the fleet (what the owner added in the
  /// admin panel), so the C4 filter always matches the admin side.
  /// Bicycle and Scooter first, then the rest A-Z.
  static Future<List<String>> fetchVehicleTypes() async {
    try {
      final rows =
          await supabase.from('vehicles').select('type').eq('is_active', true);
      final types = <String>{
        for (final r in rows)
          if (r['type'] is String && (r['type'] as String).trim().isNotEmpty)
            (r['type'] as String).trim(),
      }.toList();
      if (types.isEmpty) return _fallbackTypes;
      int rank(String t) {
        final i = _typeOrder.indexOf(t);
        return i == -1 ? _typeOrder.length : i;
      }

      types.sort((a, b) {
        final c = rank(a).compareTo(rank(b));
        return c != 0 ? c : a.compareTo(b);
      });
      return types;
    } catch (_) {
      return _fallbackTypes;
    }
  }

  /// Cancels the customer's own booking (pending payment, or paid and not yet
  /// started). Customers cannot UPDATE rentals directly (RLS), so this calls
  /// the database function cancel_my_booking.
  /// Returns the amount the shop has to refund (0 if nothing was paid).
  /// Throws PostgrestException with a readable message if it is not allowed.
  static Future<double> cancelBooking(String rentalId) async {
    final res = await supabase
        .rpc('cancel_my_booking', params: {'p_rental_id': rentalId});
    if (res is Map && res['refund_due'] is num) {
      return (res['refund_due'] as num).toDouble();
    }
    return 0;
  }
}