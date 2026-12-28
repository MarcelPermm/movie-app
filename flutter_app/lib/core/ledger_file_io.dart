import 'dart:io';
import 'package:path_provider/path_provider.dart';

Directory? _androidStorage;
String? classicUsername() => null;
Future<void> initLedgerStorage() async {
  if (Platform.isAndroid) _androidStorage = await getApplicationSupportDirectory();
}

/// Отдельный файл на устройстве, вне кэша и очереди синхронизации.
File? _file(int uid) {
  if (Platform.isAndroid && _androidStorage!=null) {
    return File('${_androidStorage!.path}/ledger-$uid.json');
  }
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
  final file = _file(uid);
  if(file == null) throw StateError('Нет хранилища бюджета');
  file.parent.createSync(recursive:true);
  final temp = File('${file.path}.tmp');
  temp.writeAsStringSync(data, flush: true);
  temp.renameSync(file.path);
}
