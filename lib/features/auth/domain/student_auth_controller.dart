import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../data/student_auth_repository.dart';

enum StudentAuthStage {
  loading,
  unauthenticated,
  needsIdVerification,
  authenticated,
}

class StudentAuthState {
  const StudentAuthState({
    required this.stage,
    this.user,
    this.isSubmitting = false,
    this.otpSentToEmail,
    this.errorMessage,
  });

  final StudentAuthStage stage;
  final FudUser? user;
  final bool isSubmitting;
  final String? otpSentToEmail;
  final String? errorMessage;

  StudentAuthState copyWith({
    StudentAuthStage? stage,
    FudUser? user,
    bool? isSubmitting,
    String? otpSentToEmail,
    String? errorMessage,
    bool clearError = false,
    bool clearOtp = false,
  }) {
    return StudentAuthState(
      stage: stage ?? this.stage,
      user: user ?? this.user,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      otpSentToEmail: clearOtp ? null : (otpSentToEmail ?? this.otpSentToEmail),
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

  static const _deviceId = 'fud-student-mobile-device';

  Future<void> bootstrap() async {
    final user = await repository.restoreSession();
    if (user == null) {
      state = const StudentAuthState(stage: StudentAuthStage.unauthenticated);
      return;
    }
    _applyAuthenticatedUser(user);
  }

  Future<void> requestEmailOtp(String email) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      await repository.requestEmailOtp(email: email.trim(), deviceId: _deviceId);
      state = state.copyWith(
        isSubmitting: false,
        otpSentToEmail: email.trim().toLowerCase(),
      );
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
    socketClient.disconnect();
    await repository.logout();
    state = const StudentAuthState(stage: StudentAuthStage.unauthenticated);
  }

  void _applyAuthenticatedUser(FudUser user, {bool forceMain = false}) {
    final needsId = !forceMain &&
        (user.studentVerificationStatus == null ||
            user.studentVerificationStatus == VerificationStatus.unsubmitted);
    socketClient.connect();
    state = StudentAuthState(
      stage: needsId ? StudentAuthStage.needsIdVerification : StudentAuthStage.authenticated,
      user: user,
    );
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
