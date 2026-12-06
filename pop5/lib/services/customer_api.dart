import 'api.dart'; // global `supabase` client

/// Customer-side calls for C3 / C4 / C7 / C12 that are not in Api.
/// Kept in its own file so it never conflicts with edits to api.dart.
class CustomerApi {
  CustomerApi._();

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