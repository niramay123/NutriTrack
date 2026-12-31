import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('nutriTrackDownloadFile')
external void _nutriTrackDownloadFile(
  String base64Data,
  String fileName,
  String mimeType,
);

Future<String> writeAggregateCsvFile({
  required String fileName,
  required String content,
}) async {
  final bytes = Uint8List.fromList(utf8.encode(content));
  return saveExportBytes(
    fileName: fileName,
    bytes: bytes,
    mimeType: 'text/csv;charset=utf-8',
  );
}

Future<String> saveExportBytes({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  _nutriTrackDownloadFile(base64Encode(bytes), fileName, mimeType);
  return '$fileName (downloaded)';
}
