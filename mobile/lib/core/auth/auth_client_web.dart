import '../security/secure_store.dart';

class AuthSessionInfo {
  const AuthSessionInfo({
    required this.userId,
    required this.staffId,
    required this.fullName,
    required this.role,
  });

  final String userId;
  final String staffId;
  final String fullName;
  final String role;
}

class AuthException implements Exception {
  const AuthException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Web stub matching [AuthClient] API without `dart:io`.
class AuthClient {
  AuthClient({
    required this.baseUrl,
    required this.secureStore,
    this.timeout = const Duration(seconds: 75),
  });

  final String baseUrl;
  final SecureStore secureStore;
  final Duration timeout;

  bool get isConfigured => false;

  Future<AuthSessionInfo> login({
    required String staffId,
    required String password,
    required String deviceId,
  }) async {
    throw const AuthException(
      'UNSUPPORTED_WEB',
      'Sign-in sync runs on the native Android app.',
    );
  }

  Future<bool> refreshSession({String? deviceId}) async => false;

  Future<void> logout() => secureStore.clearSession();
}
