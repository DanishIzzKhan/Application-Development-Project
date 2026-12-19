import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c1e_reset_password.dart';

class EnterResetCodeScreen extends StatefulWidget {
  final String channel;
  final String target;
  final int cooldownSeconds;

  const EnterResetCodeScreen({
    super.key,
    required this.channel,
    required this.target,
    this.cooldownSeconds = 60,
  });

  @override
  State<EnterResetCodeScreen> createState() => _EnterResetCodeScreenState();
}

class _EnterResetCodeScreenState extends State<EnterResetCodeScreen> {
  final _otp = TextEditingController();

  DateTime? _cooldownUntil;
  Timer? _cooldownTimer;
  String? _errorText;
  bool _loading = false;
  bool _resending = false;

  @override
  void initState() {
    super.initState();
    _otp.addListener(_clearError);
    if (widget.cooldownSeconds > 0) {
      _startCooldown(widget.cooldownSeconds);
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  int get _cooldownRemaining {
    final until = _cooldownUntil;
    if (until == null) return 0;
    final ms = until.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return 0;
    return (ms + 999) ~/ 1000;
  }

  void _startCooldown(int seconds) {
    _cooldownUntil = DateTime.now().add(Duration(seconds: seconds));
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownRemaining == 0) timer.cancel();
      setState(() {});
    });
  }

  Future<void> _verifyOtp() async {
    if (_loading || _resending) return;

    final code = _otp.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      const msg = 'Please enter the 6-digit verification code.';
      setState(() => _errorText = msg);
      showToast(context, msg);
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      final res = await Api.verifyOtp(
        channel: widget.channel,
        purpose: 'password_reset',
        target: widget.target,
        code: code,
      );
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResetPasswordScreen(
            channel: widget.channel,
            target: res.target,
            verificationToken: res.verificationToken,
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.message);
      showToast(context, e.message);
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e, 'Verification failed'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendCode() async {
    if (_loading || _resending || _cooldownRemaining > 0) return;

    setState(() {
      _resending = true;
      _errorText = null;
    });

    try {
      final res = await Api.sendOtp(
        channel: widget.channel,
        purpose: 'password_reset',
        target: widget.target,
      );
      if (!mounted) return;

      final via = widget.channel == 'sms' ? 'SMS' : 'Email';
      setState(() {
        _otp.clear();
        _startCooldown(res.cooldownSeconds);
      });
      showToast(
        context,
        'A new 6-digit code has been sent via $via to ${res.target}.',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.message);
      showToast(context, e.message);
    } catch (e) {
      if (mounted) {
        showToast(context, friendlyError(e, 'Failed to resend code'));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSms = widget.channel == 'sms';
    final cooldown = _cooldownRemaining;

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(color: AppColors.text2),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Enter Reset Code',
                      style: inter(24, weight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    isSms
                        ? 'We sent a 6-digit SMS verification code to ${widget.target}.'
                        : 'We sent a 6-digit verification code to ${widget.target}.',
                    style: inter(14, color: AppColors.text2),
                  ),
                  const SizedBox(height: 32),
                  AppField(
                    label: isSms
                        ? 'Verification Code (SMS)'
                        : 'Verification Code (Email)',
                    hint: '6-digit code',
                    controller: _otp,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorText!,
                      style: inter(12, color: Colors.red.shade700),
                    ),
                  ],
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: 'Verify Code',
                    loading: _loading,
                    onPressed: _verifyOtp,
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: _resending
                        ? Text(
                            'Sending new code...',
                            style: inter(14, color: AppColors.text2),
                          )
                        : cooldown > 0
                            ? Text(
                                'Didn\'t receive code? Resend in ${cooldown}s',
                                style: inter(14, color: AppColors.text2),
                              )
                            : GestureDetector(
                                onTap: _resendCode,
                                child: Text(
                                  'Didn\'t receive code? Resend',
                                  style: inter(14, weight: FontWeight.w600),
                                ),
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
