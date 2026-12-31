import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

/// Opens a browser-local SQLite WASM database (IndexedDB/OPFS via Drift worker)
/// for Chrome review without changing native Android storage behavior.
QueryExecutor openLocalDatabase({String fileName = 'nutritrack.sqlite'}) {
  return DatabaseConnection.delayed(
    Future(() async {
      final dbName = fileName.replaceAll(RegExp(r'\.sqlite$'), '');
      final result = await WasmDatabase.open(
        databaseName: dbName,
        sqlite3Uri: Uri.parse('sqlite3.wasm'),
        driftWorkerUri: Uri.parse('drift_worker.js'),
      );
      return result.resolvedExecutor;
    }),
  );
}
