import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../database/app_database.dart';
import '../security/secure_store.dart';
import 'sync_engine.dart';

/// Production Spring Boot REST implementation of [SyncRemoteClient].
///
/// Enforces HTTPS for non-loopback hosts, attaches the Bearer JWT from
/// [SecureStore], and maps HTTP 401/409/5xx cleanly without logging child PII.
class HttpSyncRemoteClient implements SyncRemoteClient {
  HttpSyncRemoteClient({
    required this.baseUrl,
    required this.secureStore,
    this.timeout = const Duration(seconds: 20),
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
  final Duration timeout;

  @override
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch) async {
    if (batch.isEmpty) return const [];
    final token = await secureStore.readAccessToken();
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
        return [
          for (final item in batch)
            SyncPushItemResult(
              idempotencyKey: item.idempotencyKey,
              outcome: RemotePushOutcome.unauthorised,
              errorCode: 'HTTP_401',
              errorSummary: 'Session expired. Sign in again to continue syncing.',
            ),
        ];
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return [
          for (final item in batch)
            SyncPushItemResult(
              idempotencyKey: item.idempotencyKey,
              outcome: RemotePushOutcome.recoverableFailure,
              errorCode: 'HTTP_${res.statusCode}',
              errorSummary: 'Server temporarily unavailable; retry queued.',
            ),
        ];
      }

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rows = (decoded['results'] as List<dynamic>? ?? const []);
      return [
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
      ];
    } on TimeoutException {
      return _allRecoverable(batch, 'TIMEOUT', 'Network timed out; retry queued.');
    } on SocketException {
      return _allRecoverable(batch, 'OFFLINE', 'No connection to server; retry queued.');
    } finally {
      client.close(force: false);
    }
  }

  @override
  Future<SyncPullResult> pullSince(String? cursor) async {
    final token = await secureStore.readAccessToken();
    if (token == null || token.isEmpty) {
      throw const HttpException('Missing auth token for delta pull');
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final qp = (cursor == null || cursor.isEmpty)
          ? ''
          : '?sinceCursor=${Uri.encodeQueryComponent(cursor)}';
      final uri = Uri.parse('$baseUrl/api/v1/sync/pull$qp');
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final res = await req.close().timeout(timeout);
      final raw = await utf8.decodeStream(res);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('Sync pull failed with HTTP ${res.statusCode}');
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return SyncPullResult(
        nextCursor: decoded['nextCursor'] as String? ?? (cursor ?? ''),
        appliedCount: (decoded['appliedCount'] as num?)?.toInt() ?? 0,
      );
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
