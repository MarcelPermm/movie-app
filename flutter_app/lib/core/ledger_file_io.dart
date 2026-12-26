import 'dart:io';

/// Отдельный файл на устройстве, вне кэша и очереди синхронизации.
File? _file(int uid) {
  if (!Platform.isWindows) return null;
  final root = Platform.environment['LOCALAPPDATA'];
  if (root == null || root.isEmpty) return null;
  return File('$root\\online.monkeyapp\\movie_app\\ledger-$uid.json');
}

String? readLedger(int uid) {
  final file = _file(uid);
  return file != null && file.existsSync() ? file.readAsStringSync() : null;
}

void writeLedger(int uid, String data) {
  final file = _file(uid)!;
  final temp = File('${file.path}.tmp');
  temp.writeAsStringSync(data, flush: true);
  temp.renameSync(file.path);
}
