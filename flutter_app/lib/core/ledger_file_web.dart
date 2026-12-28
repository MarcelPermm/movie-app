import 'dart:js_interop';
import 'dart:convert';

@JS('localStorage.getItem')
external JSString? _get(JSString key);

@JS('localStorage.setItem')
external void _put(JSString key, JSString data);

Future<void> initLedgerStorage() async {}
String? classicUsername() {
  try {
    final raw = _get('film_user'.toJS)?.toDart;
    if (raw == null) return null;
    return jsonDecode(raw)['username'] as String?;
  } catch (_) {
    return null;
  }
}

String? readLedger(int uid) => _get('monkey.ledger.v1.$uid'.toJS)?.toDart;
void writeLedger(int uid, String data) =>
    _put('monkey.ledger.v1.$uid'.toJS, data.toJS);
