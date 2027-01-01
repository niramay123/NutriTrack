import '../auth/auth_client.dart';
import '../database/app_database.dart';
import '../security/secure_store.dart';
import 'sync_engine.dart';

/// Web review stub for [SyncRemoteClient] so Chrome builds compile cleanly
/// without `dart:io` `HttpClient`. Field sync runs on the native Android app.
class HttpSyncRemoteClient implements SyncRemoteClient {
  HttpSyncRemoteClient({
    required this.baseUrl,
    required this.secureStore,
    this.authClient,
    this.timeout = const Duration(seconds: 75),
  });

  final String baseUrl;
  final SecureStore secureStore;
  final AuthClient? authClient;
  final Duration timeout;

  @override
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch) async {
    return [
      for (final item in batch)
        SyncPushItemResult(
          idempotencyKey: item.idempotencyKey,
          outcome: RemotePushOutcome.recoverableFailure,
          errorCode: 'WEB_PREVIEW',
          errorSummary:
              'Remote sync runs on Android; queued locally in browser review.',
        ),
    ];
  }

  @override
  Future<SyncPullResult> pullSince(String? cursor) async {
    return SyncPullResult(nextCursor: cursor ?? '', appliedCount: 0);
  }

  Future<Map<String, dynamic>> fetchSnapshot() async {
    throw UnsupportedError('Cloud restore runs on the native Android app.');
  }
}
