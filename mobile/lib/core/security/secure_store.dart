import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted Android Keystore-backed credential & device-ID storage
/// (docs/SECURITY_REQUIREMENTS.md §3).
///
/// Never stores plaintext passwords or child PII.
class SecureStore {
  SecureStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // v11 default: RSA-OAEP key wrap + AES-GCM-NoPadding storage (API 23+).
              aOptions: AndroidOptions(),
            );

  final FlutterSecureStorage _storage;

  static const _kAccessToken = 'nt_access_token';
  static const _kRefreshToken = 'nt_refresh_token';
  static const _kDeviceId = 'nt_device_id';
  static const _kSessionUserId = 'nt_session_user_id';

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required String userId,
  }) async {
    await _storage.write(key: _kAccessToken, value: accessToken);
    await _storage.write(key: _kRefreshToken, value: refreshToken);
    await _storage.write(key: _kSessionUserId, value: userId);
  }

  Future<String?> readAccessToken() => _storage.read(key: _kAccessToken);
  Future<String?> readRefreshToken() => _storage.read(key: _kRefreshToken);
  Future<String?> readSessionUserId() => _storage.read(key: _kSessionUserId);

  Future<void> clearSession() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kSessionUserId);
  }

  Future<String?> readDeviceId() => _storage.read(key: _kDeviceId);
  Future<void> saveDeviceId(String id) =>
      _storage.write(key: _kDeviceId, value: id);
}
