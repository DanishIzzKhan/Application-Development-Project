import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns any error into a short, plain sentence for the user.
/// [action] is what we were trying to do, e.g. 'Could not log in'.
/// The raw error is still printed to the debug console for you.
String friendlyError(Object error, [String? action]) {
  debugPrint('friendlyError: ${error.runtimeType}: $error');
  String join(String reason) => action == null ? reason : '$action. $reason';
  final low = error.toString().toLowerCase();

  // No internet, or the server cannot be reached.
  if (low.contains('socketexception') ||
      low.contains('failed host lookup') ||
      low.contains('xmlhttprequest') ||
      low.contains('clientexception') ||
      low.contains('connection closed') ||
      low.contains('connection refused') ||
      low.contains('network is unreachable') ||
      low.contains('timeoutexception') ||
      low.contains('timed out')) {
    return join('Check your internet connection and try again.');
  }

  if (error is AuthException) {
    final m = error.message.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'Wrong phone number, email or password.';
    }
    if (m.contains('already registered') || m.contains('already been registered')) {
      return 'An account with these details already exists.';
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return 'Too many attempts. Please wait a minute and try again.';
    }
    if (m.contains('same password') || m.contains('different from the old')) {
      return 'Choose a different password from your current one.';
    }
    if (m.contains('characters')) return error.message; // password rules
    if (m.contains('expired') || (m.contains('invalid') && m.contains('token'))) {
      return 'That code is wrong or has expired. Please try again.';
    }
    if (m.contains('jwt') || m.contains('session')) {
      return 'Your session has expired. Please log in again.';
    }
    return join('Please try again.');
  }

  if (error is PostgrestException) {
    final code = error.code ?? '';
    // Messages written by our own database functions (RAISE EXCEPTION) are
    // already readable, e.g. "This vehicle is already booked for that time."
    if (code == 'P0001') return error.message;
    if (code == '42501' ||
        low.contains('row-level security') ||
        low.contains('permission denied')) {
      return join("You don't have permission to do that.");
    }
    if (code == '23505') return join('That already exists.');
    if (code == '23503') return join('This is linked to other records.');
    if (code == '23514' || code == '22P02' || code == '23502') {
      return join('Some details are not valid. Please check and try again.');
    }
    if (code.startsWith('PGRST3') || low.contains('jwt')) {
      return 'Your session has expired. Please log in again.';
    }
    if (code == 'PGRST202' || code == '42883' || code == '42P01' || code == 'PGRST205') {
      return join('This feature is not ready yet. Please contact the shop.');
    }
    return join('Something went wrong. Please try again.');
  }

  if (error is StorageException) {
    return join('The file could not be uploaded. Try a smaller photo.');
  }
  if (error is FunctionException) {
    return join('The payment service did not respond. Please try again.');
  }
  return join('Something went wrong. Please try again.');
}