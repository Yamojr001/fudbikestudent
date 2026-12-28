import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

class StudentAuthRepository {
  static const String _defaultGoogleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '429597388480-6i36u7pesejjtj39t4qfakhr74krro63.apps.googleusercontent.com',
  );

  StudentAuthRepository({
    required this.apiClient,
    GoogleSignIn? googleSignIn,
  }) : _googleSignIn = googleSignIn ??
            GoogleSignIn(
              scopes: const ['email', 'profile'],
              serverClientId: _defaultGoogleServerClientId,
            );

  final FudApiClient apiClient;
  final GoogleSignIn _googleSignIn;

  Future<FudUser?> restoreSession() {
    return apiClient.restorePersistentSession();
  }

  Future<String?> readLastEmail() => apiClient.tokenStorage.readLastEmail();

  Future<bool> shouldRequireAppUnlock(FudUser user) async {
    final appLock = await apiClient.tokenStorage.isAppLockEnabled();
    final bioEnabled = await apiClient.tokenStorage.isBiometricEnabled();
    if (!appLock && !bioEnabled) return false;
    return bioEnabled || user.hasPin;
  }

  Future<AccountCheckResult> checkAccount(String email) {
    return apiClient.checkAccount(email);
  }

  Future<AuthSession> loginWithPin({
    required String email,
    required String pin,
    required String deviceId,
  }) {
    return apiClient.loginWithPin(email: email, pin: pin, deviceId: deviceId);
  }

  Future<int> requestEmailOtp({required String email, required String deviceId}) {
    return apiClient.requestEmailOtp(email: email, deviceId: deviceId);
  }

  Future<AuthSession> verifyEmailOtp({
    required String email,
    required String code,
    required String deviceId,
  }) {
    return apiClient.verifyEmailOtp(
      email: email,
      code: code,
      deviceId: deviceId,
      intendedRole: 'STUDENT',
    );
  }

  Future<AuthSession> signInWithGoogle({required String deviceId}) async {
    final account = await _googleSignIn.signIn();
    if (account == null) {
      throw Exception('Google sign-in was cancelled');
    }
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw Exception('Google ID token unavailable on this device configuration');
    }
    return apiClient.signInWithGoogle(
      idToken: idToken,
      deviceId: deviceId,
      intendedRole: 'STUDENT',
    );
  }

  Future<String> uploadIdEvidence({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: fileName),
    });
    final res = await apiClient.rawDio.post<Map<String, dynamic>>(
      '/files/upload',
      queryParameters: {'folder': 'student-id'},
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );
    return res.data!['fileKey'] as String;
  }

  Future<void> submitStudentVerification({
    required String fullName,
    required String phone,
    required String faculty,
    required String idType,
    required String idNumber,
    required String idPhotoKey,
  }) async {
    await apiClient.rawDio.post<void>(
      '/student/verification',
      data: {
        'fullName': fullName,
        'phone': phone,
        'faculty': faculty,
        'idType': idType,
        'idNumber': idNumber,
        'idPhotoKey': idPhotoKey,
      },
    );
  }

  Future<void> logout() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Ignore if Google Sign-In was not active
    }
    await apiClient.logout();
  }
}

final studentAuthRepositoryProvider = Provider<StudentAuthRepository>((ref) {
  return StudentAuthRepository(apiClient: ref.watch(fudApiClientProvider));
});
