import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

/// Customer-side HitPay calls. They go through Supabase Edge Functions, so the
/// HitPay API key is never inside the app.
class HitpayApi {
  static Future<String> createPayment({
    required String rentalId,
    required String method,
  }) async {
    try {
      final res = await supabase.functions.invoke(
        'hitpay-create-payment',
        body: {'rental_id': rentalId, 'method': method},
      );
      final data = res.data;
      if (data is Map && data['url'] is String) return data['url'] as String;
      throw 'The payment page link is missing.';
    } on FunctionException catch (e) {
      throw _message(e);
    }
  }

  /// Late charge the owner added with "Pay later": creates the HitPay page for it.
  static Future<String> createLatePayment(String paymentId) async {
    try {
      final res = await supabase.functions
          .invoke('hitpay-create-late-payment', body: {'payment_id': paymentId});
      final data = res.data;
      if (data is Map && data['url'] is String) return data['url'] as String;
      throw 'The payment page link is missing.';
    } on FunctionException catch (e) {
      throw _message(e);
    }
  }

  /// True once HitPay confirmed the late charge.
  static Future<bool> checkLatePayment(String paymentId) async {
    final res = await supabase.functions
        .invoke('hitpay-check-late-payment', body: {'payment_id': paymentId});
    final data = res.data;
    return data is Map && data['paid'] == true;
  }

  /// Customer: starts saving (or replacing) a card. Returns the HitPay page to open.
  static Future<String> startSaveCard() async {
    try {
      final res = await supabase.functions.invoke('hitpay-save-card', body: {});
      final data = res.data;
      if (data is Map && data['url'] is String) return data['url'] as String;
      throw 'The card page link is missing.';
    } on FunctionException catch (e) {
      throw _message(e);
    }
  }

  /// Asks the server whether a card is attached now. Null when there is no card.
  static Future<({String brand, String last4, bool isNew})?> checkSavedCard() async {
    final res = await supabase.functions.invoke('hitpay-check-saved-card', body: {});
    final data = res.data;
    if (data is Map && data['saved'] == true) {
      return (
        brand: (data['brand'] ?? 'Card').toString(),
        last4: (data['last4'] ?? '').toString(),
        isNew: data['new_card'] == true,
      );
    }
    return null;
  }

  /// Owner: charges the customer's saved card for the pending late charge of a
  /// rental that was just ended with "Pay later".
  /// Returns 'charged', 'no_card', 'nothing_to_charge' or 'failed'.
  static Future<({String status, String? message})> chargeLate(
      String rentalId) async {
    try {
      final res = await supabase.functions
          .invoke('hitpay-charge-late', body: {'rental_id': rentalId});
      final data = res.data;
      if (data is Map) {
        return (
          status: (data['status'] ?? 'failed').toString(),
          message: data['message']?.toString(),
        );
      }
      return (status: 'failed', message: null);
    } on FunctionException catch (e) {
      return (status: 'failed', message: _message(e));
    } catch (_) {
      return (status: 'failed', message: null);
    }
  }

  /// Opens the HitPay page in the browser (a new tab on web).
  static Future<void> openCheckout(String url) async {
    final ok = await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication);
    if (!ok) throw 'Could not open the payment page.';
  }

  /// Asks the server whether the payment went through. True once the booking is paid.
  static Future<bool> checkPayment(String rentalId) async {
    final res = await supabase.functions
        .invoke('hitpay-check-payment', body: {'rental_id': rentalId});
    final data = res.data;
    return data is Map && data['paid'] == true;
  }

  static String _message(FunctionException e) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return e.reasonPhrase ?? 'Payment error (${e.status}).';
  }
}