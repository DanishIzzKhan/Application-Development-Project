import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/registration_data.dart';
import '../models/vehicle.dart';

SupabaseClient get supabase => Supabase.instance.client;

/// Owner-editable rules from `shop_settings` (shown on C5).
class ShopRules {
  final int graceMinutes;
  final double lateRate;
  const ShopRules(this.graceMinutes, this.lateRate);

  String get lateRateLabel => lateRate > 0
      ? 'RM ${lateRate.toStringAsFixed(2)}'
      : AppConfig.lateFeeLabel;
}

class Api {
  // ---------- helpers ----------

  /// 012-345 6789 -> +60123456789
  static String normalizePhone(String raw) {
    final p = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (p.startsWith('+')) return p;
    if (p.startsWith('0')) return '+6$p';
    if (p.startsWith('60')) return '+$p';
    return '+60$p';
  }

  /// With AppConfig.uiPreviewMode = true a failed call returns sample data.
  static Future<T> _orPreview<T>(
      Future<T> Function() real, T Function() sample) async {
    try {
      return await real().timeout(const Duration(seconds: 8));
    } catch (e) {
      if (AppConfig.uiPreviewMode) {
        debugPrint('Preview mode: Supabase call failed, using sample data. $e');
        return sample();
      }
      rethrow;
    }
  }

  // ---------- C1 login (Supabase Auth) ----------

  /// [identifier] is a phone number or an email.
  static Future<void> signIn(String identifier, String password) =>
      _orPreview<void>(() async {
        final id = identifier.trim();
        var email = id;
        if (!id.contains('@')) {
          final res = await supabase.rpc('get_email_by_phone',
              params: {'p_phone': normalizePhone(id)});
          if (res == null || (res as String).isEmpty) {
            throw const AuthException(
                'No account found for this phone number.');
          }
          email = res;
        }
        await supabase.auth
            .signInWithPassword(email: email, password: password);
      }, () {});

  // ---------- C2 / C2b create account ----------

  /// Returns 'username', 'phone' or null (no conflict).
  static Future<String?> signupConflict(String username, String phone) =>
      _orPreview<String?>(() async {
        final res = await supabase.rpc('signup_conflict',
            params: {'p_username': username, 'p_phone': phone});
        return res as String?;
      }, () => null);

  /// Supabase Auth sign-up (a database trigger creates the `users` row),
  /// then uploads the IC photos and saves their paths on that row.
  static Future<void> createAccount(
    RegistrationData d, {
    required XFile icFront,
    required XFile icBack,
  }) =>
      _orPreview<void>(() async {
        final res = await supabase.auth.signUp(
          email: d.email,
          password: d.password,
          data: {
            'full_name': d.fullName,
            'username': d.username,
            'phone': d.phone,
          },
        );
        if (res.session == null) {
          throw const AuthException(
              'Account created but not signed in. In Supabase go to Authentication -> Providers -> Email and turn off "Confirm email" while developing.');
        }

        final uid = res.user!.id;
        final bucket = supabase.storage.from('ic-documents');
        final frontPath = '$uid/front.jpg';
        final backPath = '$uid/back.jpg';
        await bucket.uploadBinary(frontPath, await icFront.readAsBytes(),
            fileOptions: FileOptions(
                upsert: true, contentType: icFront.mimeType ?? 'image/jpeg'));
        await bucket.uploadBinary(backPath, await icBack.readAsBytes(),
            fileOptions: FileOptions(
                upsert: true, contentType: icBack.mimeType ?? 'image/jpeg'));

        final updated = await supabase
            .from('users')
            .update({
              'ic_front_path': frontPath,
              'ic_back_path': backPath,
              'accepted_ic_storage': true,
              'accepted_terms': true,
            })
            .eq('id', uid)
            .select('id');
        if (updated.isEmpty) {
          throw Exception(
              'Your profile row was not created. Run the Supabase Auth migration first.');
        }
      }, () {});

  // ---------- OTP verification (SMS / Email via Edge Functions) ----------

  static Future _invokeOtpFunction(
    String name,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await supabase.functions
          .invoke(name, body: body)
          .timeout(const Duration(seconds: 15));
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw const AuthException('Unexpected response from server.');
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map &&
          details['error'] is String &&
          (details['error'] as String).isNotEmpty) {
        throw AuthException(details['error'] as String);
      }
      if (details is String && details.trim().isNotEmpty) {
        throw AuthException(details.trim());
      }
      throw const AuthException('Request failed. Please try again.');
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Please check your connection and try again.',
      );
    }
  }

  static String _normalizeOtpTarget(String channel, String raw) {
    final trimmed = raw.trim();
    return channel == 'sms' ? normalizePhone(trimmed) : trimmed.toLowerCase();
  }

  /// Sends a 6-digit OTP via [channel] ('sms' or 'email') for [purpose]
  /// ('signup' or 'password_reset').
  static Future<({String target, int cooldownSeconds, int expiresInSeconds})>
      sendOtp({
    required String channel,
    required String purpose,
    required String target,
  }) async {
    final normalized = _normalizeOtpTarget(channel, target);
    final data = await _invokeOtpFunction('send-otp', {
      'channel': channel,
      'purpose': purpose,
      'target': normalized,
    });
    return (
      target: (data['target'] as String?) ?? normalized,
      cooldownSeconds: (data['cooldown_seconds'] as num?)?.toInt() ?? 60,
      expiresInSeconds: (data['expires_in_seconds'] as num?)?.toInt() ?? 600,
    );
  }

  /// Verifies a 6-digit OTP and returns a one-time verification token.
  static Future<
          ({String target, String verificationToken, int expiresInSeconds})>
      verifyOtp({
    required String channel,
    required String purpose,
    required String target,
    required String code,
  }) async {
    final normalized = _normalizeOtpTarget(channel, target);
    final data = await _invokeOtpFunction('verify-otp', {
      'channel': channel,
      'purpose': purpose,
      'target': normalized,
      'code': code.trim(),
    });
    final token = data['verification_token'] as String?;
    if (token == null || token.isEmpty) {
      throw const AuthException('Server did not return a verification token.');
    }
    return (
      target: (data['target'] as String?) ?? normalized,
      verificationToken: token,
      expiresInSeconds: (data['expires_in_seconds'] as num?)?.toInt() ?? 600,
    );
  }

  /// Resets a user's password using the token returned by [verifyOtp].
  static Future<void> resetPasswordWithOtp({
    required String channel,
    required String target,
    required String verificationToken,
    required String newPassword,
  }) async {
    final normalized = _normalizeOtpTarget(channel, target);
    await _invokeOtpFunction('reset-password', {
      'channel': channel,
      'target': normalized,
      'verification_token': verificationToken,
      'new_password': newPassword,
    });
  }

  // ---------- C3 / C4 vehicles ----------

  static Future<List<Vehicle>> fetchVehicles(VehicleFilter f) =>
      _orPreview<List<Vehicle>>(() async {
        var q = supabase.from('vehicles').select().eq('is_active', true);
        if (f.type != null) q = q.eq('type', f.type!);
        if (f.availableOnly) q = q.eq('status', 'Available');

        final rows = f.sort == VehicleSort.lowestPrice
            ? await q.order('rate_per_block', ascending: true).order('id')
            : await q.order('id');
        return rows.map((m) => Vehicle.fromMap(m)).toList();
      }, () => _sampleVehicles(f));

  // ---------- O9 / O10 owner fleet management ----------

  static Future<List<Vehicle>> fetchOwnerVehicles() =>
      _orPreview<List<Vehicle>>(() async {
        final rows = await supabase
            .from('vehicles')
            .select()
            .eq('is_active', true)
            .order('id');
        return rows.map((m) => Vehicle.fromMap(m)).toList();
      }, () => List<Vehicle>.from(_sample));

  static Future<void> upsertVehicle({
    required String id,
    required String type,
    required double ratePerBlock,
    required double lateRatePerBlock,
    required String status,
    String? displayName,
    XFile? photoFile,
    String? existingPhotoUrl,
  }) =>
      _orPreview<void>(() async {
        var photoUrl = existingPhotoUrl;
        if (photoFile != null) {
          try {
            final cleanId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
            final path =
                '$cleanId-${DateTime.now().millisecondsSinceEpoch}.jpg';
            final bucket = supabase.storage.from('vehicle-photos');
            await bucket.uploadBinary(
              path,
              await photoFile.readAsBytes(),
              fileOptions: FileOptions(
                upsert: true,
                contentType: photoFile.mimeType ?? 'image/jpeg',
              ),
            );
            photoUrl = bucket.getPublicUrl(path);
          } catch (e) {
            debugPrint('Vehicle photo upload skipped: $e');
          }
        }

        await supabase.from('vehicles').upsert({
          'id': id,
          'type': type,
          'rate_per_block': ratePerBlock,
          'late_rate_per_block': lateRatePerBlock,
          'status': status,
          'is_active': true,
          'display_name': (displayName == null || displayName.trim().isEmpty)
              ? null
              : displayName.trim(),
          if (photoUrl != null) 'photo_url': photoUrl,
        });
      }, () {});

  static Future<void> deleteVehicle(String id) => _orPreview<void>(() async {
        await supabase
            .from('vehicles')
            .update({'is_active': false}).eq('id', id);
      }, () {});

  /// Banner on C3: the customer's rental that is checked in / running.
  static Future<({String id, String vehicle, DateTime end})?>
      fetchActiveRental() =>
          _orPreview<({String id, String vehicle, DateTime end})?>(() async {
            final uid = supabase.auth.currentUser?.id;
            if (uid == null) return null;
            final rows = await supabase
                .from('rentals')
                .select(
                    'id, scheduled_end_time, vehicles(id, type, display_name)')
                .eq('customer_id', uid)
                .inFilter('status', ['checked_in', 'active'])
                .order('scheduled_end_time')
                .limit(1);
            if (rows.isEmpty) return null;
            final r = rows.first;
            final v = r['vehicles'] as Map;
            return (
              id: r['id'] as String,
              vehicle: (((v['display_name'] ?? '') as String).trim().isNotEmpty
                  ? (v['display_name'] as String).trim()
                  : '${v['type']} ${v['id']}'),
              end: DateTime.parse(r['scheduled_end_time'] as String).toLocal(),
            );
          },
              () => (
                    id: 'RNT-10000',
                    vehicle: 'Bicycle BK-01',
                    end: DateTime.now().add(const Duration(minutes: 42)),
                  ));

  /// Number on the Notifications tab.
  static Future<int> fetchUnreadCount() => _orPreview<int>(() async {
        final uid = supabase.auth.currentUser?.id;
        if (uid == null) return 0;
        final rows = await supabase
            .from('notifications')
            .select('id')
            .eq('user_id', uid)
            .isFilter('read_at', null);
        return rows.length;
      }, () => 2);

  // ---------- O8 owner alerts ----------

  static Future<List<dynamic>> fetchOwnerAlerts() =>
      _orPreview<List<dynamic>>(() async {
        final uid = supabase.auth.currentUser?.id;
        if (uid == null) return [];
        final rows = await supabase
            .from('notifications')
            .select()
            .eq('user_id', uid)
            .order('created_at', ascending: false);
        return List<dynamic>.from(rows);
      }, () => _sampleOwnerAlerts);

  static Future<void> markNotificationRead(String id) =>
      _orPreview<void>(() async {
        await supabase.from('notifications').update(
            {'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
      }, () {});

  static Future<void> markAllNotificationsRead() => _orPreview<void>(() async {
        final uid = supabase.auth.currentUser?.id;
        if (uid == null) return;
        await supabase
            .from('notifications')
            .update({'read_at': DateTime.now().toUtc().toIso8601String()})
            .eq('user_id', uid)
            .isFilter('read_at', null);
      }, () {});

  static Future<void> markNotificationsUnread(List<String> ids) =>
      _orPreview<void>(() async {
        if (ids.isEmpty) return;
        await supabase
            .from('notifications')
            .update({'read_at': null}).inFilter('id', ids);
      }, () {});

  // ---------- C5 booking ----------

  static Future<ShopRules> fetchShopRules() => _orPreview<ShopRules>(() async {
        final r = await supabase
            .from('shop_settings')
            .select('grace_minutes, late_rate')
            .eq('id', 1)
            .single();
        return ShopRules((r['grace_minutes'] as num).toInt(),
            (r['late_rate'] as num).toDouble());
      }, () => const ShopRules(5, 0));

  /// Creates a booking for the currently authenticated customer.
  /// A database trigger sets the price, end time, codes and status.
  static Future<String> createBooking({
    required Vehicle vehicle,
    required DateTime start,
    required int durationMinutes,
  }) =>
      _orPreview<String>(() async {
        final uid = supabase.auth.currentUser?.id;

        if (uid == null) {
          throw Exception('Please sign in before making a booking.');
        }

        final profile = await supabase
            .from('users')
            .select('id')
            .eq('id', uid)
            .maybeSingle();

        if (profile == null) {
          throw Exception(
              'Customer profile not found. Please check your account registration.');
        }

        final row = await supabase
            .from('rentals')
            .insert({
              'customer_id': uid,
              'vehicle_id': vehicle.id,
              'scheduled_start_time': start.toUtc().toIso8601String(),
              'blocks_booked': durationMinutes ~/ 20,
            })
            .select('id')
            .single();

        return row['id'] as String;
      }, () => 'RNT-${DateTime.now().millisecondsSinceEpoch % 100000}');

  static String get lateFee => AppConfig.lateFeeLabel;

  // ---------- Authentication helpers ----------

  static Future<String?> fetchMyRole() async {
    final uid = supabase.auth.currentUser?.id;

    if (uid == null) return null;

    final row =
        await supabase.from('users').select('role').eq('id', uid).maybeSingle();

    return row?['role'] as String?;
  }

  static Future<void> signOut() async {
    await supabase.auth.signOut();
  }

  // ---------- O16 shop settings (ADP-138) ----------

  static Future fetchShopSettings() => _orPreview(() async {
        final row = await supabase
            .from('shop_settings')
            .select()
            .eq('id', 1)
            .maybeSingle();
        if (row == null) return _sampleShopSettings;
        return Map.from(row);
      }, () => _sampleShopSettings);

  static Future<void> updateShopSettings(Map<String, dynamic> updates) =>
      _orPreview<void>(() async {
        await supabase.from('shop_settings').update({
          ...updates,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', 1);
      }, () {});

  static Map get _sampleShopSettings => {
        'id': 1,
        'default_rate': 8.00,
        'grace_minutes': 5,
        'late_rate': 10.00,
        'auto_charge_limit': 3,
        'auto_charge_late': true,
        'notify_overdue': true,
        'notify_leaves_park': true,
        'notify_lost_signal': true,
        'geofence_radius_meters': 500,
      };

  // ---------- sample data (preview mode only) ----------

  static const _sample = [
    Vehicle(
      id: 'BK-01',
      type: 'Bicycle',
      pricePer20Min: 10,
      lateRatePer20Min: 10,
      status: 'Available',
    ),
    Vehicle(
      id: 'BK-02',
      type: 'Bicycle',
      pricePer20Min: 10,
      lateRatePer20Min: 10,
      status: 'Available',
    ),
    Vehicle(
      id: 'SC-01',
      type: 'Scooter',
      pricePer20Min: 10,
      lateRatePer20Min: 10,
      status: 'Available',
    ),
    Vehicle(
      id: 'PB-01',
      type: 'Pushbike',
      pricePer20Min: 5,
      lateRatePer20Min: 5,
      status: 'Available',
    ),
    Vehicle(
      id: 'BS-01',
      type: 'Bubble Stick',
      pricePer20Min: 5,
      lateRatePer20Min: 5,
      status: 'Available',
    ),
  ];

  static final List<dynamic> _sampleOwnerAlerts = [
    {
      'id': 'sample-1',
      'title': 'Auto-charge failed',
      'body': 'Scooter S02 · card declined · collect RM 10.00 at return',
      'type': 'payment_failed',
      'is_urgent': true,
      'read_at': null,
      'created_at':
          DateTime.now().subtract(const Duration(minutes: 2)).toIso8601String(),
    },
    {
      'id': 'sample-2',
      'title': '3 late charges · not returned',
      'body': 'Bicycle B03 · 1 hr late · auto-charging stopped',
      'type': 'late_charge',
      'is_urgent': true,
      'read_at': null,
      'created_at': DateTime.now()
          .subtract(const Duration(minutes: 12))
          .toIso8601String(),
    },
    {
      'id': 'sample-3',
      'title': 'Left Kulai Park',
      'body': 'Scooter S02 · ahmad_rides is outside the park boundary',
      'type': 'geofence',
      'is_urgent': true,
      'read_at': null,
      'created_at': DateTime.now()
          .subtract(const Duration(minutes: 18))
          .toIso8601String(),
    },
  ];

  static List<Vehicle> _sampleVehicles(VehicleFilter f) {
    final list = _sample.where((v) {
      if (f.type != null && v.type != f.type) return false;
      if (f.availableOnly && !v.isAvailable) return false;
      return true;
    }).toList();
    list.sort((a, b) {
      if (f.sort == VehicleSort.lowestPrice &&
          a.pricePer20Min != b.pricePer20Min) {
        return a.pricePer20Min.compareTo(b.pricePer20Min);
      }
      return a.id.compareTo(b.id);
    });
    return list;
  }
}
