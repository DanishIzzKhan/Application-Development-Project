import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import 'c2_create_account.dart';
import 'c1c_forgot_password.dart';
import 'role_gate.dart';


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_id.text.trim().isEmpty || _password.text.isEmpty) {
      showToast(context, 'Enter your phone number or email and password.');
      return;
    }
    setState(() => _loading = true);
    try {
      await Api.signIn(_id.text, _password.text);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        // RoleGate checks users.role: owner -> owner app, customer -> C3.
        MaterialPageRoute(builder: (_) => const RoleGate()),
        (_) => false,
      );
    } on AuthException catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e, 'Could not log in'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Gradient hero with the riding bicycle
            Container(
              padding: EdgeInsets.fromLTRB(
                  28, MediaQuery.of(context).padding.top + 36, 28, 44),
              decoration: const BoxDecoration(
                gradient: AppColors.heroGradient,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(36)),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const BikeLoader(size: 120),
                  ),
                  const SizedBox(height: 22),
                  Text('ISYGEAR Rentals',
                      textAlign: TextAlign.center,
                      style: inter(28,
                          weight: FontWeight.w800, color: Colors.white)),
                  const SizedBox(height: 6),
                  Text('Bicycle and scooter rental at Kulai Park',
                      textAlign: TextAlign.center,
                      style: inter(14,
                          weight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.85))),
                ],
              ),
            ),
            FadeSlideIn(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Welcome back',
                        style: inter(22, weight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('Log in to book your next ride.',
                        style: inter(14, color: AppColors.text2)),
                    const SizedBox(height: 24),
                    AppField(
                      label: 'Phone number or email',
                      hint: 'e.g. 012-345 6789',
                      controller: _id,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    AppField(
                      label: 'Password',
                      hint: '••••••••',
                      controller: _password,
                      obscure: true,
                      textInputAction: TextInputAction.done,
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Pressable(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ForgotPasswordScreen(),
                          ),
                        ),
                        child: Text(
                          'Forgot password?',
                          style: inter(13.5,
                              weight: FontWeight.w700, color: AppColors.teal),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    PrimaryButton(
                        label: 'Log in', loading: _loading, onPressed: _login),
                    const SizedBox(height: 20),
                    Pressable(
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const CreateAccountScreen())),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text.rich(
                          TextSpan(
                            style: inter(14, color: AppColors.text2),
                            children: [
                              const TextSpan(text: 'New customer? '),
                              TextSpan(
                                  text: 'Create an account',
                                  style: inter(14,
                                      weight: FontWeight.w700,
                                      color: AppColors.teal)),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
