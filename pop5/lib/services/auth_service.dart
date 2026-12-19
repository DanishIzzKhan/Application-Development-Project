import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String webRedirectUrl = 'http://localhost:3000';
  static const String mobileRedirectUrl = 'com.example.pop5://login-callback';

  String get redirectUrl => kIsWeb ? webRedirectUrl : mobileRedirectUrl;

  User? get currentUser => _client.auth.currentUser;
  Session? get currentSession => _client.auth.currentSession;
  Stream<AuthState> get onAuthStateChange => _client.auth.onAuthStateChange;

  /// Converts Malaysian numbers like "012-345 6789" into "+60123456789".
  static String normalizeMalaysiaPhone(String input) {
    final cleaned = input.replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.isEmpty) return '';
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.startsWith('0')) return '+60${cleaned.substring(1)}';
    if (cleaned.startsWith('60')) return '+$cleaned';
    return '+60$cleaned';
  }

  static bool isValidE164(String phone) {
    return RegExp(r'^\+\d{9,15}$').hasMatch(phone);
  }

  static bool isValidEmail(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());
  }

  /// Creates an account with Email + password and sends the 6-digit email PIN.
  /// full_name and username are stored in auth metadata until OTP is verified,
  /// because Supabase does not create a logged-in session before verification.
  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String username,
  }) {
    final cleanEmail = email.trim().toLowerCase();
    if (!isValidEmail(cleanEmail)) {
      throw const FormatException('Please enter a valid email address.');
    }
    return _client.auth.signUp(
      email: cleanEmail,
      password: password,
      data: {
        'full_name': fullName.trim(),
        'username': username.trim(),
      },
    );
  }

  Future<AuthResponse> verifyEmailSignupOtp({
    required String email,
    required String code,
  }) {
    return _client.auth.verifyOTP(
      type: OtpType.signup,
      email: email.trim().toLowerCase(),
      token: code.trim(),
    );
  }

  Future<void> resendEmailSignupOtp(String email) async {
    await _client.auth.resend(
      type: OtpType.signup,
      email: email.trim().toLowerCase(),
    );
  }

  /// Creates an account with Phone + password and triggers your send-sms hook.
  Future<AuthResponse> signUpWithPhone({
    required String phone,
    required String password,
    required String fullName,
    required String username,
  }) {
    final normalized = normalizeMalaysiaPhone(phone);
    if (!isValidE164(normalized)) {
      throw const FormatException(
        'Please enter a valid phone number (e.g. 012-345 6789).',
      );
    }
    return _client.auth.signUp(
      phone: normalized,
      password: password,
      data: {
        'full_name': fullName.trim(),
        'username': username.trim(),
      },
    );
  }

  Future<AuthResponse> verifyPhoneSignupOtp({
    required String phone,
    required String code,
  }) {
    final normalized = normalizeMalaysiaPhone(phone);
    return _client.auth.verifyOTP(
      type: OtpType.sms,
      phone: normalized,
      token: code.trim(),
    );
  }

  Future<void> resendPhoneSignupOtp(String phone) async {
    final normalized = normalizeMalaysiaPhone(phone);
    await _client.auth.resend(
      type: OtpType.sms,
      phone: normalized,
    );
  }

  /// Allows signing in with either an email address or a phone number.
  Future<AuthResponse> signInWithPassword({
    required String emailOrPhone,
    required String password,
  }) {
    final raw = emailOrPhone.trim();
    if (raw.contains('@')) {
      return _client.auth.signInWithPassword(
        email: raw.toLowerCase(),
        password: password,
      );
    }
    final normalized = normalizeMalaysiaPhone(raw);
    if (!isValidE164(normalized)) {
      throw const FormatException(
        'Enter a valid email address or phone number.',
      );
    }
    return _client.auth.signInWithPassword(
      phone: normalized,
      password: password,
    );
  }

  Future<bool> signInWithGoogle() {
    return _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectUrl,
      authScreenLaunchMode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  static String friendlyError(Object error) {
    if (error is AuthException) return error.message;
    if (error is FormatException) return error.message;
    if (error is PostgrestException) return error.message;
    return error.toString();
  }
}
