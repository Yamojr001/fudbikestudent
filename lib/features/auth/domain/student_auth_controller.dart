import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../data/student_auth_repository.dart';

enum StudentAuthStage {
  loading,
  unauthenticated,
  locked,
  needsIdVerification,
  authenticated,
}

class StudentAuthState {
  const StudentAuthState({
    required this.stage,
    this.user,
    this.isSubmitting = false,
    this.rememberedEmail,
    this.otpSentToEmail,
    this.otpResendSecondsRemaining = 0,
    this.pinLoginEmail,
    this.statusMessage,
    this.errorMessage,
  });

  final StudentAuthStage stage;
  final FudUser? user;
  final bool isSubmitting;
  final String? rememberedEmail;
  final String? otpSentToEmail;
  final int otpResendSecondsRemaining;
  final String? pinLoginEmail;
  final String? statusMessage;
  final String? errorMessage;

  StudentAuthState copyWith({
    StudentAuthStage? stage,
    FudUser? user,
    bool? isSubmitting,
    String? rememberedEmail,
    String? otpSentToEmail,
    int? otpResendSecondsRemaining,
    String? pinLoginEmail,
    String? statusMessage,
    String? errorMessage,
    bool clearError = false,
    bool clearStatus = false,
    bool clearOtp = false,
    bool clearPinEmail = false,
  }) {
    return StudentAuthState(
      stage: stage ?? this.stage,
      user: user ?? this.user,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      rememberedEmail: rememberedEmail ?? this.rememberedEmail,
      otpSentToEmail: clearOtp ? null : (otpSentToEmail ?? this.otpSentToEmail),
      otpResendSecondsRemaining:
          clearOtp ? 0 : (otpResendSecondsRemaining ?? this.otpResendSecondsRemaining),
      pinLoginEmail: clearPinEmail ? null : (pinLoginEmail ?? this.pinLoginEmail),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class StudentAuthController extends StateNotifier<StudentAuthState> {
  StudentAuthController({
    required this.repository,
    required this.socketClient,
  }) : super(const StudentAuthState(stage: StudentAuthStage.loading));

  final StudentAuthRepository repository;
  final FudSocketClient socketClient;
  Timer? _otpResendTimer;

  static const _deviceId = 'fud-student-mobile-device';

  void _startOtpResendCooldown(int seconds) {
    _otpResendTimer?.cancel();
    final safeSeconds = seconds > 0 ? seconds : 60;
    state = state.copyWith(otpResendSecondsRemaining: safeSeconds);
    _otpResendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = state.otpResendSecondsRemaining - 1;
      if (next <= 0) {
        timer.cancel();
        state = state.copyWith(otpResendSecondsRemaining: 0);
      } else {
        state = state.copyWith(otpResendSecondsRemaining: next);
      }
    });
  }

  void _stopOtpResendCooldown() {
    _otpResendTimer?.cancel();
    _otpResendTimer = null;
  }

  Future<void> bootstrap() async {
    final lastEmail = await repository.readLastEmail();
    final user = await repository.restoreSession();
    if (user == null) {
      state = StudentAuthState(
        stage: StudentAuthStage.unauthenticated,
        rememberedEmail: lastEmail,
      );
      return;
    }

    final requireUnlock = await repository.shouldRequireAppUnlock(user);
    if (requireUnlock) {
      state = StudentAuthState(
        stage: StudentAuthStage.locked,
        user: user,
        rememberedEmail: user.email,
      );
      return;
    }

    _applyAuthenticatedUser(user);
  }

  void completeQuickUnlock() {
    final user = state.user;
    if (user == null) {
      state = const StudentAuthState(stage: StudentAuthStage.unauthenticated);
      return;
    }
    _applyAuthenticatedUser(user);
  }

  /// Existing student accounts with a Login PIN go straight to PIN sign-in;
  /// new accounts or accounts without a PIN receive Email OTP automatically.
  Future<void> continueWithEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return;

    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      clearStatus: true,
      clearOtp: true,
      clearPinEmail: true,
    );
    try {
      final check = await repository.checkAccount(normalized);
      if (check.exists && check.hasPin) {
        state = state.copyWith(
          isSubmitting: false,
          pinLoginEmail: normalized,
          rememberedEmail: normalized,
        );
        return;
      }

      final cooldown = await repository.requestEmailOtp(email: normalized, deviceId: _deviceId);
      state = state.copyWith(
        isSubmitting: false,
        otpSentToEmail: normalized,
        rememberedEmail: normalized,
      );
      _startOtpResendCooldown(cooldown);
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  Future<void> loginWithPin(String email, String pin) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final session = await repository.loginWithPin(
        email: email.trim(),
        pin: pin.trim(),
        deviceId: _deviceId,
      );
      _applyAuthenticatedUser(session.user);
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  Future<void> requestEmailOtp(String email) async {
    final normalized = email.trim().toLowerCase();
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      clearStatus: true,
      clearPinEmail: true,
    );
    try {
      final cooldown = await repository.requestEmailOtp(email: normalized, deviceId: _deviceId);
      state = state.copyWith(
        isSubmitting: false,
        otpSentToEmail: normalized,
        rememberedEmail: normalized,
      );
      _startOtpResendCooldown(cooldown);
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  Future<void> resendEmailOtp() async {
    final email = state.otpSentToEmail;
    if (email == null || state.otpResendSecondsRemaining > 0 || state.isSubmitting) return;
    state = state.copyWith(isSubmitting: true, clearError: true, clearStatus: true);
    try {
      final cooldown = await repository.requestEmailOtp(email: email, deviceId: _deviceId);
      state = state.copyWith(
        isSubmitting: false,
        statusMessage: 'A new 6-digit code was sent to $email.',
      );
      _startOtpResendCooldown(cooldown);
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  Future<void> verifyEmailOtp(String email, String code) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final session = await repository.verifyEmailOtp(
        email: email.trim(),
        code: code.trim(),
        deviceId: _deviceId,
      );
      _applyAuthenticatedUser(session.user);
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  void resetSignInStep() {
    _stopOtpResendCooldown();
    state = state.copyWith(
      clearOtp: true,
      clearPinEmail: true,
      clearError: true,
      clearStatus: true,
    );
  }

  void markPinConfigured() {
    final current = state.user;
    if (current != null) {
      state = state.copyWith(user: current.copyWith(hasPin: true));
    }
  }

  Future<void> signInWithGoogle() async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final session = await repository.signInWithGoogle(deviceId: _deviceId);
      _applyAuthenticatedUser(session.user);
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  Future<void> submitVerification({
    required String fullName,
    required String phone,
    required String faculty,
    required String idType,
    required String idNumber,
    required Uint8List evidenceBytes,
    required String evidenceFileName,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final photoKey = await repository.uploadIdEvidence(
        bytes: evidenceBytes,
        fileName: evidenceFileName,
      );
      await repository.submitStudentVerification(
        fullName: fullName,
        phone: phone,
        faculty: faculty,
        idType: idType,
        idNumber: idNumber,
        idPhotoKey: photoKey,
      );
      final refreshed = await repository.restoreSession();
      if (refreshed != null) {
        _applyAuthenticatedUser(refreshed, forceMain: true);
      } else {
        state = state.copyWith(
          isSubmitting: false,
          stage: StudentAuthStage.authenticated,
        );
      }
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: _cleanError(e));
    }
  }

  Future<void> logout() async {
    final email = state.user?.email ?? state.rememberedEmail;
    socketClient.disconnect();
    await repository.logout();
    state = StudentAuthState(
      stage: StudentAuthStage.unauthenticated,
      rememberedEmail: email,
    );
  }

  void _applyAuthenticatedUser(FudUser user, {bool forceMain = false}) {
    _stopOtpResendCooldown();
    final needsId = !forceMain &&
        (user.studentVerificationStatus == null ||
            user.studentVerificationStatus == VerificationStatus.unsubmitted);
    socketClient.connect();
    state = StudentAuthState(
      stage: needsId ? StudentAuthStage.needsIdVerification : StudentAuthStage.authenticated,
      user: user,
      rememberedEmail: user.email,
    );
  }

  @override
  void dispose() {
    _stopOtpResendCooldown();
    super.dispose();
  }

  String _cleanError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        return msg is List ? msg.join(', ') : msg.toString();
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout) {
        return 'Cannot reach API (${repository.apiClient.config.apiBaseUrl}). Make sure the backend is running.';
      }
    }
    final raw = error.toString();
    if (raw.contains('Exception: ')) return raw.replaceFirst('Exception: ', '');
    return 'Unable to complete request. Check your connection and try again.';
  }
}

final studentAuthProvider =
    StateNotifierProvider<StudentAuthController, StudentAuthState>((ref) {
  return StudentAuthController(
    repository: ref.watch(studentAuthRepositoryProvider),
    socketClient: ref.watch(fudSocketClientProvider),
  );
});
