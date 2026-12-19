import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c1_login.dart';

class ResetPasswordScreen extends StatefulWidget {
  /// true  = opened from the password recovery email link
  /// false = opened normally, e.g. from Settings (or OTP recovery when the
  ///         fields below are provided)
  final bool isRecovery;
  final String? channel;
  final String? target;
  final String? verificationToken;

  const ResetPasswordScreen({
    super.key,
    this.isRecovery = false,
    this.channel,
    this.target,
    this.verificationToken,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  String? _errorText;
  bool _loading = false;

  bool get _isOtpRecovery =>
      (widget.channel?.isNotEmpty ?? false) &&
      (widget.target?.isNotEmpty ?? false) &&
      (widget.verificationToken?.isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    _newPassword.addListener(_clearError);
    _confirmPassword.addListener(_clearError);
  }

  @override
  void dispose() {
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  void _goToLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _onBack() async {
    if (_isOtpRecovery || !widget.isRecovery) {
      Navigator.of(context).maybePop();
      return;
    }
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    if (mounted) _goToLogin();
  }

  Future<void> _updatePassword() async {
    if (_loading) return;

    final password = _newPassword.text;
    final confirm = _confirmPassword.text;

    if (password.isEmpty || confirm.isEmpty) {
      const msg = 'Please fill in both password fields.';
      setState(() => _errorText = msg);
      showToast(context, msg);
      return;
    }
    if (password.length < 8) {
      const msg = 'Password must be at least 8 characters.';
      setState(() => _errorText = msg);
      showToast(context, msg);
      return;
    }
    if (password != confirm) {
      const msg = 'Passwords do not match.';
      setState(() => _errorText = msg);
      showToast(context, msg);
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      if (_isOtpRecovery) {
        await Api.resetPasswordWithOtp(
          channel: widget.channel!,
          target: widget.target!,
          verificationToken: widget.verificationToken!,
          newPassword: password,
        );
        if (!mounted) return;
        showToast(context, 'Password updated successfully! Please log in.');
        _goToLogin();
        return;
      }

      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      if (!mounted) return;

      if (!widget.isRecovery) {
        showToast(context, 'Password updated successfully!');
        Navigator.of(context).pop();
        return;
      }

      showToast(context, 'Password updated successfully! Please log in.');
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      _goToLogin();
    } on AuthException catch (e) {
      if (!mounted) return;
      final msg = _isOtpRecovery ? e.message : friendlyError(e);
      setState(() => _errorText = msg);
      showToast(context, msg);
    } catch (e) {
      if (mounted) {
        showToast(context, friendlyError(e, 'Failed to update password'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _onBack,
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Create New Password',
                      style: inter(24, weight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    'Your new password must be different from previously used passwords.',
                    style: inter(14, color: AppColors.text2),
                  ),
                  const SizedBox(height: 32),
                  AppField(
                    label: 'New Password*',
                    hint: 'At least 8 characters',
                    controller: _newPassword,
                    obscure: true,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  AppField(
                    label: 'Confirm Password*',
                    hint: 'Re-enter your new password',
                    controller: _confirmPassword,
                    obscure: true,
                    textInputAction: TextInputAction.done,
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _errorText!,
                      style: inter(12, color: Colors.red.shade700),
                    ),
                  ],
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: 'Reset Password',
                    loading: _loading,
                    onPressed: _updatePassword,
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
