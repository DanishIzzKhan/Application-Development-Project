import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c1d_enter_reset_code.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _phone = TextEditingController();
  final _email = TextEditingController();

  String _channel = 'sms';
  String? _errorText;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _phone.addListener(_clearError);
    _email.addListener(_clearError);
  }

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  void _setChannel(String value) {
    if (_channel == value) return;
    setState(() {
      _channel = value;
      _errorText = null;
    });
  }

  bool _isValidPhone(String raw) {
    final n = raw.replaceAll(RegExp(r'[^0-9]'), '').length;
    return n >= 9 && n <= 13;
  }

  bool _isValidEmail(String raw) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(raw.trim());

  Future<void> _sendResetCode() async {
    if (_loading) return;

    final channel = _channel;
    String target;
    if (channel == 'sms') {
      final raw = _phone.text.trim();
      if (!_isValidPhone(raw)) {
        const msg = 'Enter a valid phone number (e.g. 012-345 6789).';
        setState(() => _errorText = msg);
        showToast(context, msg);
        return;
      }
      target = Api.normalizePhone(raw);
    } else {
      final raw = _email.text.trim().toLowerCase();
      if (!_isValidEmail(raw)) {
        const msg = 'Enter a valid email address.';
        setState(() => _errorText = msg);
        showToast(context, msg);
        return;
      }
      target = raw;
    }

    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      final res = await Api.sendOtp(
        channel: channel,
        purpose: 'password_reset',
        target: target,
      );
      if (!mounted) return;

      final via = channel == 'sms' ? 'SMS' : 'Email';
      showToast(context, 'Reset code sent via $via to ${res.target}.');
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EnterResetCodeScreen(
            channel: channel,
            target: res.target,
            cooldownSeconds: res.cooldownSeconds,
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.message);
      showToast(context, e.message);
    } catch (e) {
      if (mounted) {
        showToast(context, friendlyError(e, 'Failed to send reset code'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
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
            onTap: _loading ? null : () => _setChannel(value),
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
        Text('Receive code via', style: inter(13, weight: FontWeight.w600)),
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

  @override
  Widget build(BuildContext context) {
    final isSms = _channel == 'sms';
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
                  Text('Forgot Password',
                      style: inter(24, weight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    isSms
                        ? 'Enter your registered phone number to receive a 6-digit recovery code via SMS.'
                        : 'Enter your registered email address to receive a 6-digit recovery code.',
                    style: inter(14, color: AppColors.text2),
                  ),
                  const SizedBox(height: 24),
                  _buildChannelToggle(),
                  const SizedBox(height: 20),
                  AppField(
                    key: ValueKey(_channel),
                    label: isSms ? 'Phone number' : 'Email address',
                    hint: isSms ? 'e.g. 012-345 6789' : 'e.g. user@example.com',
                    controller: isSms ? _phone : _email,
                    keyboardType: isSms
                        ? TextInputType.phone
                        : TextInputType.emailAddress,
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
                    label: 'Send Code',
                    loading: _loading,
                    onPressed: _sendResetCode,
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
