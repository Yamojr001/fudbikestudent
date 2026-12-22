import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../domain/student_auth_controller.dart';

class StudentSignInScreen extends ConsumerStatefulWidget {
  const StudentSignInScreen({super.key});

  @override
  ConsumerState<StudentSignInScreen> createState() => _StudentSignInScreenState();
}

class _StudentSignInScreenState extends ConsumerState<StudentSignInScreen> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(studentAuthProvider);
    final controller = ref.read(studentAuthProvider.notifier);
    final awaitingOtp = auth.otpSentToEmail != null;

    return Scaffold(
      backgroundColor: FudColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              // Brand header matching Stitch Student Sign Up
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: FudColors.primary,
                          borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                        ),
                        child: const Icon(
                          Icons.two_wheeler,
                          color: FudColors.onPrimary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('FUD BIKE', style: FudTypography.labelLg()),
                    ],
                  ),
                  const FudStatusBadge(
                    label: 'Student',
                    tone: FudBadgeTone.primary,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Join FUD Bike', style: FudTypography.headlineMd()),
              const SizedBox(height: 4),
              Text(
                'Sign in with Google or your email OTP to ride safely across Federal University Dutse.',
                style: FudTypography.bodySm(),
              ),
              const SizedBox(height: 20),

              if (auth.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FudColors.dangerContainer,
                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                    border: Border.all(color: FudColors.danger),
                  ),
                  child: Text(
                    auth.errorMessage!,
                    style: FudTypography.bodySm(color: FudColors.onDangerContainer),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Continue with Google
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: auth.isSubmitting ? null : controller.signInWithGoogle,
                  icon: const Icon(Icons.g_mobiledata, size: 26, color: FudColors.primary),
                  label: Text('Continue with Google', style: FudTypography.labelLg()),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  const Expanded(child: Divider(color: FudColors.outlineVariant)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text('Or sign in with Email OTP', style: FudTypography.labelSm()),
                  ),
                  const Expanded(child: Divider(color: FudColors.outlineVariant)),
                ],
              ),
              const SizedBox(height: 16),

              // Email & OTP card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Email Address', style: FudTypography.labelMd()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          hintText: 'student@fud.edu.ng',
                        ),
                      ),
                      if (awaitingOtp) ...[
                        const SizedBox(height: 14),
                        Text(
                          '6-Digit Code sent to ${auth.otpSentToEmail}',
                          style: FudTypography.labelMd(color: FudColors.primary),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _otpController,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            hintText: 'Enter 6-digit OTP',
                            counterText: '',
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FudPrimaryButton(
                        label: awaitingOtp ? 'Verify Code & Continue' : 'Send Email OTP',
                        isLoading: auth.isSubmitting,
                        onPressed: () {
                          final email = _emailController.text.trim();
                          if (email.isEmpty) return;
                          if (awaitingOtp) {
                            controller.verifyEmailOtp(email, _otpController.text.trim());
                          } else {
                            controller.requestEmailOtp(email);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
