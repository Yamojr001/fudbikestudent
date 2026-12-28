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
  final _pinController = TextEditingController();
  bool _prefilledEmail = false;

  String _formatCountdown(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(studentAuthProvider);
    final controller = ref.read(studentAuthProvider.notifier);

    if (!_prefilledEmail &&
        _emailController.text.isEmpty &&
        auth.rememberedEmail != null &&
        auth.rememberedEmail!.isNotEmpty) {
      _prefilledEmail = true;
      _emailController.text = auth.rememberedEmail!;
    }

    final awaitingOtp = auth.otpSentToEmail != null;
    final awaitingPin = auth.pinLoginEmail != null;

    return Scaffold(
      backgroundColor: FudColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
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
                'Returning students sign in with their Login PIN. New accounts verify once with Email OTP or Google.',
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

              if (auth.statusMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FudColors.primaryContainer,
                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                    border: Border.all(color: FudColors.primary),
                  ),
                  child: Text(
                    auth.statusMessage!,
                    style: FudTypography.bodySm(color: FudColors.onPrimaryContainer),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: auth.isSubmitting ? null : controller.signInWithGoogle,
                  icon: const FudGoogleMark(size: 20),
                  label: Text('Continue with Google', style: FudTypography.labelLg()),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  const Expanded(child: Divider(color: FudColors.outlineVariant)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text('Or sign in with PIN / Email', style: FudTypography.labelSm()),
                  ),
                  const Expanded(child: Divider(color: FudColors.outlineVariant)),
                ],
              ),
              const SizedBox(height: 16),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Email Address', style: FudTypography.labelMd()),
                          if (awaitingPin || awaitingOtp)
                            TextButton(
                              onPressed: () {
                                _otpController.clear();
                                _pinController.clear();
                                controller.resetSignInStep();
                              },
                              child: Text(
                                'Change Email',
                                style: FudTypography.labelSm(color: FudColors.primary),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _emailController,
                        enabled: !awaitingPin && !awaitingOtp,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          hintText: 'student@fud.edu.ng',
                        ),
                      ),

                      if (awaitingPin) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Enter Login PIN for ${auth.pinLoginEmail}',
                          style: FudTypography.labelMd(color: FudColors.primary),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _pinController,
                          keyboardType: TextInputType.number,
                          obscureText: true,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            hintText: '4–6 digit Login PIN',
                            counterText: '',
                          ),
                          onSubmitted: (_) {
                            controller.loginWithPin(
                              auth.pinLoginEmail!,
                              _pinController.text.trim(),
                            );
                          },
                        ),
                      ],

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
                        label: awaitingPin
                            ? 'Sign In with PIN'
                            : awaitingOtp
                                ? 'Verify Code & Continue'
                                : 'Continue with Email / PIN',
                        isLoading: auth.isSubmitting,
                        onPressed: () {
                          final email = _emailController.text.trim();
                          if (email.isEmpty) return;
                          if (awaitingPin) {
                            controller.loginWithPin(auth.pinLoginEmail!, _pinController.text.trim());
                          } else if (awaitingOtp) {
                            controller.verifyEmailOtp(email, _otpController.text.trim());
                          } else {
                            controller.continueWithEmail(email);
                          }
                        },
                      ),

                      if (awaitingOtp) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: TextButton(
                            onPressed: (auth.isSubmitting || auth.otpResendSecondsRemaining > 0)
                                ? null
                                : () {
                                    _otpController.clear();
                                    controller.resendEmailOtp();
                                  },
                            child: Text(
                              auth.otpResendSecondsRemaining > 0
                                  ? 'Resend OTP in ${_formatCountdown(auth.otpResendSecondsRemaining)}'
                                  : 'Resend OTP',
                              style: FudTypography.labelSm(
                                color: auth.otpResendSecondsRemaining > 0
                                    ? FudColors.onSurfaceVariant
                                    : FudColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ],

                      if (awaitingPin) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: TextButton(
                            onPressed: auth.isSubmitting
                                ? null
                                : () => controller.requestEmailOtp(auth.pinLoginEmail!),
                            child: Text(
                              'Forgot PIN? Send Email OTP instead',
                              style: FudTypography.labelSm(color: FudColors.onSurfaceVariant),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const FudLegalFooterNotice(),
            ],
          ),
        ),
      ),
    );
  }
}
