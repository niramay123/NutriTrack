import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// Real Spring Boot authentication client with HTTPS enforcement,
/// 75-second timeout (covers Render free-tier cold start), and single-flight
/// rotating refresh token handling.
class AuthClient {
  AuthClient({
    required this.baseUrl,
    required this.secureStore,
    this.timeout = const Duration(seconds: 120),
  }) {
    if (baseUrl.isNotEmpty) {
      final uri = Uri.parse(baseUrl);
      final isLocal = uri.host == 'localhost' ||
          uri.host == '127.0.0.1' ||
          uri.host == '10.0.2.2';
      if (uri.scheme != 'https' && !isLocal) {
        throw ArgumentError('Auth endpoint must use HTTPS (TLS 1.2+).');
      }
    }
  }

  final String baseUrl;
  final SecureStore secureStore;
  final Duration timeout;
  Future<bool>? _inFlightRefresh;

  bool get isConfigured => baseUrl.isNotEmpty;

  Future<AuthSessionInfo> login({
    required String staffId,
    required String password,
    required String deviceId,
  }) async {
    if (!isConfigured) {
      throw const AuthException(
        'NOT_CONFIGURED',
        'Server URL is not configured in this build.',
      );
    }
    final cleanId = staffId.trim();
    if (cleanId.isEmpty || password.isEmpty) {
      throw const AuthException(
        'MISSING_FIELDS',
        'Enter both your Staff ID and password.',
      );
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/auth/login');
      final req = await client.postUrl(uri).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'staffId': cleanId,
        'password': password,
        'deviceId': deviceId,
      }));
      final res = await req.close().timeout(timeout);
      final raw = await utf8.decodeStream(res);

      if (res.statusCode == HttpStatus.unauthorized) {
        throw const AuthException(
          'INVALID_CREDENTIALS',
          'Invalid Staff ID or password.',
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AuthException(
          'HTTP_${res.statusCode}',
          'Server returned an error (${res.statusCode}). Please try again.',
        );
      }

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final user = decoded['user'] as Map<String, dynamic>;
      final session = AuthSessionInfo(
        userId: user['id'] as String,
        staffId: user['staffId'] as String? ?? cleanId,
        fullName: user['fullName'] as String? ?? cleanId,
        role: user['role'] as String? ?? 'FIELD_WORKER',
      );
      await secureStore.saveTokens(
        accessToken: decoded['accessToken'] as String,
        refreshToken: decoded['refreshToken'] as String,
        userId: session.userId,
        staffId: session.staffId,
        fullName: session.fullName,
        role: session.role,
      );
      return session;
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw const AuthException(
        'TIMEOUT',
        'Server took too long to respond. Wait a moment and tap Sign in again.',
      );
    } on SocketException {
      throw const AuthException(
        'OFFLINE',
        'No internet connection. Connect once to sign in.',
      );
    } finally {
      client.close(force: false);
    }
  }

  /// Refreshes the 15-minute access token using the rotating refresh token.
  /// Returns `true` if refreshed successfully, `false` if re-login is needed.
  Future<bool> refreshSession({String? deviceId}) {
    final active = _inFlightRefresh;
    if (active != null) return active;
    final fut = _doRefresh(deviceId: deviceId);
    _inFlightRefresh = fut;
    return fut.whenComplete(() => _inFlightRefresh = null);
  }

  Future<bool> _doRefresh({String? deviceId}) async {
    if (!isConfigured) return false;
    final refreshToken = await secureStore.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/auth/refresh');
      final req = await client.postUrl(uri).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'refreshToken': refreshToken,
        'deviceId': ?deviceId,
      }));
      final res = await req.close().timeout(timeout);
      final raw = await utf8.decodeStream(res);
      if (res.statusCode == HttpStatus.unauthorized) {
        await secureStore.clearSession();
        return false;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return false;
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final user = decoded['user'] as Map<String, dynamic>;
      await secureStore.saveTokens(
        accessToken: decoded['accessToken'] as String,
        refreshToken: decoded['refreshToken'] as String,
        userId: user['id'] as String,
        staffId: user['staffId'] as String?,
        fullName: user['fullName'] as String?,
        role: user['role'] as String?,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: false);
    }
  }

  /// Best-effort remote token revocation followed by guaranteed local clear.
  Future<void> logout() async {
    final token = await secureStore.readAccessToken();
    final refresh = await secureStore.readRefreshToken();
    if (isConfigured && token != null && refresh != null) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      try {
        final uri = Uri.parse('$baseUrl/api/v1/auth/logout');
        final req = await client
            .postUrl(uri)
            .timeout(const Duration(seconds: 10));
        req.headers.contentType = ContentType.json;
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        req.write(jsonEncode({'refreshToken': refresh}));
        await req.close().timeout(const Duration(seconds: 10));
      } catch (_) {
        // Offline sign-out still clears local tokens safely.
      } finally {
        client.close(force: false);
      }
    }
    await secureStore.clearSession();
  }
}
