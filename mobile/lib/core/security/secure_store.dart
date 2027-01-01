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
  static const _kSessionStaffId = 'nt_session_staff_id';
  static const _kSessionFullName = 'nt_session_full_name';
  static const _kSessionRole = 'nt_session_role';

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required String userId,
    String? staffId,
    String? fullName,
    String? role,
  }) async {
    await _storage.write(key: _kAccessToken, value: accessToken);
    await _storage.write(key: _kRefreshToken, value: refreshToken);
    await _storage.write(key: _kSessionUserId, value: userId);
    if (staffId != null) {
      await _storage.write(key: _kSessionStaffId, value: staffId);
    }
    if (fullName != null) {
      await _storage.write(key: _kSessionFullName, value: fullName);
    }
    if (role != null) {
      await _storage.write(key: _kSessionRole, value: role);
    }
  }

  Future<String?> readAccessToken() => _storage.read(key: _kAccessToken);
  Future<String?> readRefreshToken() => _storage.read(key: _kRefreshToken);
  Future<String?> readSessionUserId() => _storage.read(key: _kSessionUserId);
  Future<String?> readSessionStaffId() => _storage.read(key: _kSessionStaffId);
  Future<String?> readSessionFullName() => _storage.read(key: _kSessionFullName);
  Future<String?> readSessionRole() => _storage.read(key: _kSessionRole);

  Future<bool> hasStoredSession() async {
    final userId = await readSessionUserId();
    final refresh = await readRefreshToken();
    return (userId != null && userId.isNotEmpty) &&
        (refresh != null && refresh.isNotEmpty);
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kSessionUserId);
    await _storage.delete(key: _kSessionStaffId);
    await _storage.delete(key: _kSessionFullName);
    await _storage.delete(key: _kSessionRole);
  }

  Future<String?> readDeviceId() => _storage.read(key: _kDeviceId);
  Future<void> saveDeviceId(String id) =>
      _storage.write(key: _kDeviceId, value: id);
}
