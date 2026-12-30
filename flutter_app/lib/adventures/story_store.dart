import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../core/local_store.dart';
import '../core/organizer.dart';
import 'adventure.dart';

/// Only narrative progress travels with the account. Treat a chapter as
/// one value in the sync merge, so conflicting saves cannot splice branches.
abstract final class StoryStore {
  static int? get owner => LocalStore.activeOwner;
  static final _deviceChanged = ValueNotifier<int>(0);
  static final watch = Listenable.merge([Organizer.watch, _deviceChanged]);

  static String _key(Adventure kind) => 'episode-${kind.name}';
  static String _local(Adventure kind, int uid) => '${_key(kind)}::u$uid';

  static Map<String, dynamic> read(Adventure kind) {
    final uid = owner;
    if (uid == null || !LocalStore.ready || kind == Adventure.alibi) return {};
    if (kind.onDevice) return LocalStore.readMap(_local(kind, uid)) ?? {};
    final value = Organizer.data[_key(kind)];
    if (value is! String) return {};
    try {
      final doc = jsonDecode(value);
      if (doc is Map<String, dynamic>) return doc;
    } on FormatException {
      // A damaged save should not make the catalog unavailable.
    }
    return {};
  }

  static Future<bool> save(Adventure kind, Map<String, dynamic> snapshot, {required int? owner}) =>
      _write(kind, snapshot, owner);
  static Future<bool> clear(Adventure kind, {required int? owner}) => _write(kind, null, owner);

  static Future<bool> _write(Adventure kind, Map<String, dynamic>? value, int? uid) async {
    if (uid == null || uid != owner || !LocalStore.ready || kind == Adventure.alibi) return false;
    try {
      if (kind.onDevice) {
        final key = _local(kind, uid);
        if (value == null) {
          await LocalStore.remove(key);
        } else {
          await LocalStore.writeMap(key, value, requireSuccess: true);
        }
        if (uid == owner) _deviceChanged.value++;
      } else {
        await Organizer.set(_key(kind), value == null ? null : jsonEncode(value));
      }
      return uid == owner;
    } on Object {
      return false;
    }
  }
}
