import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AtlasFileCancelled implements Exception {
  const AtlasFileCancelled();
}

const _json = XTypeGroup(
  label: 'JSON',
  extensions: ['json'],
  mimeTypes: ['application/json'],
  uniformTypeIdentifiers: ['public.json'],
);
const _max = 5 * 1024 * 1024;

Future<String?> readAtlasFile() async {
  final file = await openFile(acceptedTypeGroups: const [_json]);
  if (file == null) return null;
  if (await file.length() > _max) {
    throw const FormatException('Файл больше 5 МБ');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length > _max) throw const FormatException('Файл больше 5 МБ');
  return utf8.decode(bytes);
}

Future<void> saveAtlasFile(String json) async {
  final name =
      'Monkey-Languages-${DateTime.now().toIso8601String().substring(0, 10)}.json';
  final bytes = Uint8List.fromList(utf8.encode(json));
  if (bytes.length > _max) throw const FormatException('Файл больше 5 МБ');
  final file = XFile.fromData(bytes, name: name, mimeType: 'application/json');
  if (kIsWeb) return file.saveTo(name);
  if (defaultTargetPlatform == TargetPlatform.android) {
    final ok = await const MethodChannel(
      'monkey/atlas/export',
    ).invokeMethod<bool>('save', {'name': name, 'bytes': bytes});
    if (ok != true) throw const AtlasFileCancelled();
    return;
  }
  final dest = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: const [_json],
  );
  if (dest == null) throw const AtlasFileCancelled();
  await file.saveTo(dest.path);
}
