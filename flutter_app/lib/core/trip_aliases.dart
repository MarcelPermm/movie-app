import 'local_store.dart';

/// A trip, its expense and a correction can all be created before the next
/// network connection. Keep the temporary -> server mapping across restarts
/// until dependent writes (including a later edit or delete) have arrived.
abstract final class TripAliases {
  static final _pending = RegExp(r'^/(trips|trip-expenses)/(-\d{10,})(/expenses)?$');
  static bool isTemporary(String path) => _pending.hasMatch(path);
  static String _key(int uid) => 'tripAliases::u$uid';

  static String resolve(int? uid, String path) {
    if (uid == null || !isTemporary(path)) return path;
    final match = _pending.firstMatch(path)!;
    final target = '/${match[1]}/${match[2]}';
    final id = LocalStore.readMap(_key(uid))?[target];
    return id is int ? '/${match[1]}/$id${match[3] ?? ''}' : path;
  }

  static int trip(int? uid, int id) {
    if (uid == null || id > -1000000000) return id;
    final stable = LocalStore.readMap(_key(uid))?['/trips/$id'];
    return stable is int ? stable : id;
  }

  static Future<void> forgetAttachments(int owner, Set<int> ids) async {
    final all = {...ids, for (final id in ids) trip(owner, id)};
    for (final field in ['tripWallet', 'tripMemories']) {
      final key = '$field::u$owner';
      final rows = LocalStore.readMap(key);
      if (rows == null) continue;
      final before = rows.length;
      rows.removeWhere((key, _) => all.contains(int.tryParse(key.split('/').first)));
      if (rows.length != before) await LocalStore.writeMap(key, rows, requireSuccess: true);
    }
    for (final id in all) {
      await LocalStore.remove('localPostcard-$id::u$owner');
    }
  }

  static Future<bool> record(int uid, String path, String ref, int id) async {
    final parent = RegExp(r'^/trips/(\d+)/expenses$').firstMatch(path);
    if (id <= 0 || (path != '/trips' && parent == null)) return false;
    final temp = int.tryParse(ref.split(':').first);
    if (temp == null || temp > -1000000000) return false;
    final isTrip = parent == null;
    final name = isTrip ? 'trips' : 'trip-expenses';
    final key = _key(uid);
    await LocalStore.writeMap(key, {...?LocalStore.readMap(key), '/$name/$temp': id}, requireSuccess: true);
    if (isTrip) {
      // Calendar, address, and packing list use the trip ID as a namespace.
      final book = 'organizer::u$uid';
      final data = LocalStore.readMap(book) ?? {};
      var changed = false;
      for (final k in data.keys.toList()) {
        if (k == 'packing-$temp' ||
            k == 'cover-$temp' ||
            k.startsWith('stop-$temp/') ||
            k.startsWith('stopDetails-$temp/')) {
          data[k.replaceFirst('-$temp', '-$id')] = data.remove(k);
          changed = true;
        }
      }
      if (changed) await LocalStore.writeMap(book, data, requireSuccess: true);
      // Device attachments must follow the trip ID without ever being
      // inserted into the cloud organizer or the outbox.
      for (final field in ['tripWallet', 'tripMemories']) {
        final storage = '$field::u$uid';
        final local = LocalStore.readMap(storage);
        if (local == null) continue;
        final keys = local.keys.where((k) => k.startsWith('$temp/')).toList();
        if (keys.isEmpty) continue;
        for (final source in keys) {
          local[source.replaceFirst('$temp/', '$id/')] = local.remove(source);
        }
        await LocalStore.writeMap(storage, local, requireSuccess: true);
      }
      final cover = 'localPostcard-$temp::u$uid';
      final picture = LocalStore.readMap(cover);
      if (picture != null) {
        await LocalStore.writeMap('localPostcard-$id::u$uid', picture, requireSuccess: true);
        await LocalStore.remove(cover);
      }
    }
    final owner = isTrip ? temp : int.parse(parent[1]!);
    final from = 'cache::trip::$owner::expenses::u$uid';
    final to = isTrip ? 'cache::trip::$id::expenses::u$uid' : from;
    final rows = LocalStore.readList(from);
    if (rows != null) {
      for (final row in rows) {
        if (isTrip) row['trip_id'] = id;
        if (!isTrip && row['id'] == temp) row['id'] = id;
      }
      await LocalStore.writeList(to, rows);
      if (from != to) await LocalStore.remove(from);
    }
    for (final k in [if (isTrip) 'cache::trips::u$uid', ...LocalStore.tripBudgetCaches(uid)]) {
      final records = LocalStore.readList(k);
      if (records == null) continue;
      var dirty = false;
      for (final row in records) {
        final e = row['expense'];
        if (isTrip && row['id'] == temp) {
          row['id'] = id;
          dirty = true;
        }
        if (e is! Map) continue;
        if (isTrip && row['trip_id'] == temp) {
          row['trip_id'] = id;
          e['trip_id'] = id;
          dirty = true;
        }
        if (!isTrip && e['id'] == temp && row['trip_id'] == owner) {
          e['id'] = id;
          dirty = true;
        }
      }
      if (dirty) await LocalStore.writeList(k, records);
    }
    return true;
  }
}
