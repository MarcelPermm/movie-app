import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';

import 'local_store.dart';
import 'progress_sync.dart';

/// Both maps travel in the existing, revisioned organizer object. Older clients
/// preserve unknown organizer fields when changing their pins or preferences.
abstract final class LifeStore {
  static int? get user => LocalStore.activeOwner;
  static final _random = Random.secure();
  static String newId() => List.generate(
    4,
    (_) => _random.nextInt(1 << 24).toRadixString(16).padLeft(6, '0'),
  ).join();

  static final changed = _listen();
  static ValueNotifier<int> _listen() {
    final result = ValueNotifier<int>(0);
    LocalStore.progressInstalled.addListener(() => result.value++);
    LocalStore.ownerChanged.addListener(() => result.value++);
    return result;
  }

  static Map<String, dynamic> _read(String field) {
    final uid = user;
    if (uid == null || !LocalStore.ready) return {};
    final raw = LocalStore.readMap('organizer::u$uid')?[field];
    return raw is Map<String, dynamic> ? raw : {};
  }

  static Map<String, dynamic> get diary => _read('diaryV6');
  static Map<String, dynamic> get atlas => _read('atlasV6');

  static Future<void> saveEntry(
    int user,
    String id,
    Map<String, dynamic>? value,
  ) {
    final records = diary;
    if (value == null) {
      records.remove(id);
    } else {
      records[id] = {...value, 'revisionId': newId()};
    }
    return _save(user, 'diaryV6', records);
  }

  static Future<void> saveAtlas(int user, Map<String, dynamic> value) =>
      _save(user, 'atlasV6', value);

  static Future<void> _save(
    int owner,
    String field,
    Map<String, dynamic> value,
  ) async {
    if (user != owner || !LocalStore.ready) {
      throw StateError('Сменился профиль');
    }
    final key = 'organizer::u$owner';
    final doc = LocalStore.readMap(key) ?? {};
    doc[field] = value;
    // Include the rest of the account in the quota. The API emits JSON with
    // spaces after separators, so reserve room for them on large documents.
    final encoded = jsonEncode(doc);
    if (encoded.length > 400000) {
      final body = jsonEncode({
        ...ProgressStore(owner).snapshot(),
        'organizer': doc,
      });
      final size =
          utf8.encode(body).length + RegExp('[,:]').allMatches(body).length;
      if (size > 5 * 1024 * 1024) {
        throw const FormatException('Недостаточно места для синхронизации');
      }
    }
    await LocalStore.writeMap(key, doc, requireSuccess: true);
    if (user == owner) changed.value++;
  }
}
