import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/registration_data.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c2b_upload_ic.dart';

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();

  String _channel = 'sms';
  String? _sentChannel;
  String? _sentTarget;
  String? _verifiedChannel;
  String? _verifiedTarget;
  String? _otpError;
  String _lastPhone = '';
  String _lastEmail = '';

  final Map<String, DateTime> _cooldownUntil = {};
  Timer? _cooldownTimer;

  bool _sendingCode = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _phone.addListener(_onTargetChanged);
    _email.addListener(_onTargetChanged);
    _code.addListener(_onCodeChanged);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    for (final c in [
      _fullName,
      _username,
      _email,
      _phone,
      _code,
      _password,
      _confirmPassword,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v, String msg) =>
      (v == null || v.trim().isEmpty) ? msg : null;

  bool _isValidPhone(String raw) {
    final n = raw.replaceAll(RegExp(r'[^0-9]'), '').length;
    return n >= 9 && n <= 13;
  }

  bool _isValidEmail(String raw) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(raw.trim());

  String get _currentTarget => _channel == 'sms'
      ? Api.normalizePhone(_phone.text)
      : _email.text.trim().toLowerCase();

  bool get _isCodeSentForCurrent =>
      _sentChannel == _channel &&
      _sentTarget != null &&
      _sentTarget == _currentTarget;

  bool get _isCurrentTargetVerified =>
      _verifiedChannel == _channel &&
      _verifiedTarget != null &&
      _verifiedTarget == _currentTarget;

  int _cooldownRemaining(String channel) {
    final until = _cooldownUntil[channel];
    if (until == null) return 0;
    final ms = until.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return 0;
    return (ms + 999) ~/ 1000;
  }

  void _startCooldown(String channel, int seconds) {
    _cooldownUntil[channel] = DateTime.now().add(Duration(seconds: seconds));
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final anyActive =
          _cooldownRemaining('sms') > 0 || _cooldownRemaining('email') > 0;
      if (!anyActive) timer.cancel();
      setState(() {});
    });
  }

  void _onTargetChanged() {
    final phoneNow = Api.normalizePhone(_phone.text);
    final emailNow = _email.text.trim().toLowerCase();
    final changed = phoneNow != _lastPhone || emailNow != _lastEmail;
    _lastPhone = phoneNow;
    _lastEmail = emailNow;
    if (changed &&
        (_otpError != null || _sentTarget != null || _verifiedTarget != null)) {
      setState(() => _otpError = null);
    }
  }

  void _onCodeChanged() {
    if (_otpError != null) {
      setState(() => _otpError = null);
    }
  }

  void _setChannel(String value) {
    if (_channel == value) return;
    setState(() {
      _channel = value;
      _code.clear();
      _otpError = null;
    });
  }

  Future<void> _sendCode() async {
    if (_sendingCode || _busy || _cooldownRemaining(_channel) > 0) return;

    if (_channel == 'sms' && !_isValidPhone(_phone.text)) {
      showToast(context, 'Enter a valid phone number first.');
      return;
    }
    if (_channel == 'email' && !_isValidEmail(_email.text)) {
      showToast(context, 'Enter a valid email address first.');
      return;
    }

    final channel = _channel;
    final target = _currentTarget;

    setState(() {
      _sendingCode = true;
      _otpError = null;
    });

    try {
      final res = await Api.sendOtp(
        channel: channel,
        purpose: 'signup',
        target: target,
      );
      if (!mounted) return;
      setState(() {
        _sentChannel = channel;
        _sentTarget = res.target;
        if (_verifiedChannel == channel && _verifiedTarget == res.target) {
          _verifiedChannel = null;
          _verifiedTarget = null;
        }
        _code.clear();
        _startCooldown(channel, res.cooldownSeconds);
      });
      final via = channel == 'sms' ? 'SMS' : 'Email';
      showToast(context, '6-digit code sent via $via to ${res.target}.');
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _otpError = e.message);
      showToast(context, e.message);
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _next() async {
    if (!_formKey.currentState!.validate()) return;

    final phone = Api.normalizePhone(_phone.text);
    final email = _email.text.trim().toLowerCase();
    final channel = _channel;
    final target = channel == 'sms' ? phone : email;
    final code = _code.text.trim();

    if (!_isCurrentTargetVerified && !RegExp(r'^\d{6}$').hasMatch(code)) {
      final msg = _isCodeSentForCurrent
          ? 'Enter the 6-digit verification code.'
          : 'Tap "Send code" and enter the 6-digit code.';
      setState(() => _otpError = msg);
      showToast(context, msg);
      return;
    }

    setState(() {
      _busy = true;
      _otpError = null;
    });

    try {
      final conflict = await Api.signupConflict(_username.text.trim(), phone);
      if (!mounted) return;
      if (conflict == 'username') {
        showToast(context, 'That username is already taken.');
        return;
      }
      if (conflict == 'phone') {
        showToast(context, 'That phone number is already registered.');
        return;
      }

      if (!_isCurrentTargetVerified) {
        final verified = await Api.verifyOtp(
          channel: channel,
          purpose: 'signup',
          target: target,
          code: code,
        );
        if (!mounted) return;
        setState(() {
          _verifiedChannel = channel;
          _verifiedTarget = verified.target;
        });
      }

      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => UploadIcScreen(
          data: RegistrationData(
            fullName: _fullName.text.trim(),
            username: _username.text.trim(),
            email: email,
            phone: phone,
            password: _password.text,
          ),
        ),
      ));
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _otpError = e.message);
      showToast(context, e.message);
    } on PostgrestException catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildChannelToggle() {
    Widget tab(String value, String label, IconData icon) {
      final selected = _channel == value;
      return Expanded(
        child: Material(
          color: selected ? AppColors.dark : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: (_busy || _sendingCode) ? null : () => _setChannel(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? Colors.white : AppColors.text2,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: inter(
                      13,
                      weight: FontWeight.w600,
                      color: selected ? Colors.white : AppColors.text2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Verify account via', style: inter(13, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.dark.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              tab('sms', 'SMS', Icons.sms_outlined),
              const SizedBox(width: 4),
              tab('email', 'Email', Icons.email_outlined),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVerificationSection() {
    final cooldown = _cooldownRemaining(_channel);
    final isVerified = _isCurrentTargetVerified;
    final codeSent = _isCodeSentForCurrent;
    final label = _channel == 'sms'
        ? 'Verification code (SMS)*'
        : 'Verification code (Email)*';

    String buttonText = 'Send code';
    if (isVerified) {
      buttonText = 'Verified';
    } else if (cooldown > 0) {
      buttonText = 'Resend (${cooldown}s)';
    } else if (codeSent) {
      buttonText = 'Resend';
    }

    final disableSend = _busy || _sendingCode || isVerified || cooldown > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: AppField(
                label: label,
                hint: '6-digit code',
                controller: _code,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: disableSend ? null : _sendCode,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: isVerified ? Colors.green.shade700 : AppColors.dark,
                    width: 1.5,
                  ),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: _sendingCode
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        buttonText,
                        style: inter(
                          14,
                          weight: FontWeight.w600,
                          color: isVerified
                              ? Colors.green.shade700
                              : AppColors.dark,
                        ),
                      ),
              ),
            ),
          ],
        ),
        if (_otpError != null) ...[
          const SizedBox(height: 6),
          Text(
            _otpError!,
            style: inter(12, color: Colors.red.shade700),
          ),
        ] else if (isVerified) ...[
          const SizedBox(height: 6),
          Text(
            _channel == 'sms'
                ? 'Phone number verified.'
                : 'Email address verified.',
            style: inter(
              12,
              weight: FontWeight.w600,
              color: Colors.green.shade700,
            ),
          ),
        ] else if (codeSent) ...[
          const SizedBox(height: 6),
          Text(
            'Code sent to $_sentTarget. Enter the 6-digit PIN and tap Next.',
            style: inter(12, color: AppColors.text2),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: const AppHeader(title: 'Create account', trailing: 'Step 1 of 2'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: FormScroll(
                children: [
                  AppField(
                    label: 'Full name*',
                    hint: 'e.g. [Full name as in IC]',
                    controller: _fullName,
                    textInputAction: TextInputAction.next,
                    validator: (v) => _required(v, 'Enter your full name'),
                  ),
                  gap,
                  AppField(
                    label: 'Username* (shown on your profile)',
                    hint: 'e.g. ahmad_rides',
                    controller: _username,
                    textInputAction: TextInputAction.next,
                    validator: (v) => RegExp(r'^[a-zA-Z0-9_]{3,20}$')
                            .hasMatch((v ?? '').trim())
                        ? null
                        : '3-20 letters, numbers or _',
                  ),
                  gap,
                  AppField(
                    label: 'Email*',
                    hint: 'e.g. name@email.com',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        _isValidEmail(v ?? '') ? null : 'Enter a valid email',
                  ),
                  gap,
                  AppField(
                    label: 'Phone number*',
                    hint: 'e.g. 012-345 6789',
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    validator: (v) => _isValidPhone(v ?? '')
                        ? null
                        : 'Enter a valid phone number',
                  ),
                  gap,
                  _buildChannelToggle(),
                  gap,
                  _buildVerificationSection(),
                  gap,
                  AppField(
                    label: 'Password*',
                    hint: 'At least 8 characters',
                    controller: _password,
                    obscure: true,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        (v ?? '').length >= 8 ? null : 'At least 8 characters',
                  ),
                  gap,
                  AppField(
                    label: 'Confirm password*',
                    hint: 'Re-enter your password',
                    controller: _confirmPassword,
                    obscure: true,
                    textInputAction: TextInputAction.done,
                    validator: (v) {
                      if ((v ?? '').isEmpty) return 'Confirm your password';
                      if (v != _password.text) return 'Passwords do not match';
                      return null;
                    },
                  ),
                  const Spacer(),
                  const SizedBox(height: 16),
                  PrimaryButton(
                      label: 'Next: upload IC',
                      loading: _busy,
                      onPressed: _next),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Text.rich(
                      TextSpan(
                        style: inter(14, color: AppColors.text2),
                        children: [
                          const TextSpan(text: 'Already have an account? '),
                          TextSpan(
                              text: 'Log in',
                              style: inter(14, weight: FontWeight.w600)),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
