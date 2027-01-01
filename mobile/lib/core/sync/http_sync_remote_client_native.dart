import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../auth/auth_client.dart';
import '../database/app_database.dart';
import '../security/secure_store.dart';
import 'sync_engine.dart';

/// Production Spring Boot REST implementation of [SyncRemoteClient].
///
/// Enforces HTTPS for non-loopback hosts, attaches the Bearer JWT from
/// [SecureStore], automatically refreshes expired 15-min tokens once via
/// [AuthClient], uses a 75 s timeout for Render free-tier cold starts, and
/// maps HTTP 401/409/5xx cleanly without logging child PII.
class HttpSyncRemoteClient implements SyncRemoteClient {
  HttpSyncRemoteClient({
    required this.baseUrl,
    required this.secureStore,
    this.authClient,
    this.timeout = const Duration(seconds: 120),
  }) {
    final uri = Uri.parse(baseUrl);
    final isLocal = uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        uri.host == '10.0.2.2';
    if (uri.scheme != 'https' && !isLocal) {
      throw ArgumentError(
        'Non-local sync endpoint must use HTTPS (TLS 1.2+).',
      );
    }
  }

  final String baseUrl;
  final SecureStore secureStore;
  final AuthClient? authClient;
  final Duration timeout;

  @override
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch) async {
    if (batch.isEmpty) return const [];
    var token = await secureStore.readAccessToken();
    if (token == null || token.isEmpty) {
      final refreshed = await (authClient?.refreshSession() ?? Future.value(false));
      if (refreshed) {
        token = await secureStore.readAccessToken();
      }
    }
    if (token == null || token.isEmpty) {
      return [
        for (final item in batch)
          SyncPushItemResult(
            idempotencyKey: item.idempotencyKey,
            outcome: RemotePushOutcome.unauthorised,
            errorCode: 'NO_TOKEN',
            errorSummary: 'Sign in required before syncing.',
          ),
      ];
    }

    var res = await _sendPush(batch, token);
    if (res.statusCode == HttpStatus.unauthorized && authClient != null) {
      final refreshed = await authClient!.refreshSession();
      if (refreshed) {
        final nextToken = await secureStore.readAccessToken();
        if (nextToken != null && nextToken.isNotEmpty) {
          res = await _sendPush(batch, nextToken);
        }
      }
    }
    return res.results;
  }

  Future<({int statusCode, List<SyncPushItemResult> results})> _sendPush(
    List<SyncQueueData> batch,
    String token,
  ) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/sync/push');
      final req = await client.postUrl(uri).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final body = jsonEncode({
        'items': [
          for (final item in batch)
            {
              'idempotencyKey': item.idempotencyKey,
              'deviceId': item.deviceId,
              'entityType': item.entityType,
              'entityId': item.entityId,
              'operationType': item.operationType,
              'payloadJson': item.payloadJson,
            },
        ],
      });
      req.write(body);
      final res = await req.close().timeout(timeout);
      final raw = await utf8.decodeStream(res);

      if (res.statusCode == HttpStatus.unauthorized) {
        return (
          statusCode: res.statusCode,
          results: [
            for (final item in batch)
              SyncPushItemResult(
                idempotencyKey: item.idempotencyKey,
                outcome: RemotePushOutcome.unauthorised,
                errorCode: 'HTTP_401',
                errorSummary:
                    'Session expired. Sign in again to continue syncing.',
              ),
          ],
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return (
          statusCode: res.statusCode,
          results: [
            for (final item in batch)
              SyncPushItemResult(
                idempotencyKey: item.idempotencyKey,
                outcome: RemotePushOutcome.recoverableFailure,
                errorCode: 'HTTP_${res.statusCode}',
                errorSummary: 'Server temporarily unavailable; retry queued.',
              ),
          ],
        );
      }

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rows = (decoded['results'] as List<dynamic>? ?? const []);
      return (
        statusCode: res.statusCode,
        results: [
          for (final entry in rows.cast<Map<String, dynamic>>())
            SyncPushItemResult(
              idempotencyKey: entry['idempotencyKey'] as String,
              outcome: switch (entry['outcome'] as String?) {
                'SYNCED' => RemotePushOutcome.synced,
                'DUPLICATE_IGNORED' => RemotePushOutcome.duplicateIgnored,
                'CONFLICT' => RemotePushOutcome.conflict,
                _ => RemotePushOutcome.recoverableFailure,
              },
              errorCode: entry['errorCode'] as String?,
              errorSummary: entry['errorSummary'] as String?,
            ),
        ],
      );
    } on TimeoutException {
      return (
        statusCode: 0,
        results: _allRecoverable(
          batch,
          'TIMEOUT',
          'Server took too long (may be waking up); retry queued.',
        ),
      );
    } on SocketException {
      return (
        statusCode: 0,
        results: _allRecoverable(
          batch,
          'OFFLINE',
          'No connection to server; retry queued.',
        ),
      );
    } finally {
      client.close(force: false);
    }
  }

  @override
  Future<SyncPullResult> pullSince(String? cursor) async {
    final token = await _ensureValidToken();
    if (token == null) {
      throw const HttpException('Missing auth token for delta pull');
    }
    final qp = (cursor == null || cursor.isEmpty)
        ? ''
        : '?sinceCursor=${Uri.encodeQueryComponent(cursor)}';
    final raw = await _getAuthorized('$baseUrl/api/v1/sync/pull$qp', token);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return SyncPullResult(
      nextCursor: decoded['nextCursor'] as String? ?? (cursor ?? ''),
      appliedCount: (decoded['appliedCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Downloads a full RBAC-scoped cloud snapshot from Neon PostgreSQL for
  /// restoring records onto a new or reset Android device.
  Future<Map<String, dynamic>> fetchSnapshot() async {
    final token = await _ensureValidToken();
    if (token == null) {
      throw const HttpException('Sign in required before restoring from cloud.');
    }
    final raw = await _getAuthorized('$baseUrl/api/v1/sync/snapshot', token);
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<String?> _ensureValidToken() async {
    var token = await secureStore.readAccessToken();
    if (token == null || token.isEmpty) {
      final refreshed =
          await (authClient?.refreshSession() ?? Future.value(false));
      if (refreshed) token = await secureStore.readAccessToken();
    }
    return (token == null || token.isEmpty) ? null : token;
  }

  Future<String> _getAuthorized(String url, String token) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(timeout);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      var res = await req.close().timeout(timeout);
      if (res.statusCode == HttpStatus.unauthorized && authClient != null) {
        final refreshed = await authClient!.refreshSession();
        if (refreshed) {
          final nextToken = await secureStore.readAccessToken();
          if (nextToken != null && nextToken.isNotEmpty) {
            final retry = await client.getUrl(Uri.parse(url)).timeout(timeout);
            retry.headers
                .set(HttpHeaders.authorizationHeader, 'Bearer $nextToken');
            res = await retry.close().timeout(timeout);
          }
        }
      }
      final raw = await utf8.decodeStream(res);
      if (res.statusCode == HttpStatus.unauthorized) {
        throw const HttpException('Session expired. Please sign in again.');
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('Server request failed (HTTP ${res.statusCode}).');
      }
      return raw;
    } finally {
      client.close(force: false);
    }
  }

  List<SyncPushItemResult> _allRecoverable(
    List<SyncQueueData> batch,
    String code,
    String summary,
  ) {
    return [
      for (final item in batch)
        SyncPushItemResult(
          idempotencyKey: item.idempotencyKey,
          outcome: RemotePushOutcome.recoverableFailure,
          errorCode: code,
          errorSummary: summary,
        ),
    ];
  }
}
