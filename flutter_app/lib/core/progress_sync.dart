import 'dart:convert';
import 'dart:math';
import 'local_store.dart';

typedef ProgressMap = Map<String, dynamic>;
ProgressMap _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : {};

bool sameProgress(dynamic a, dynamic b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && sameProgress(a[k], b[k]));
  }
  if (a is List && b is List) {
    return a.length == b.length &&
        a.asMap().entries.every((e) => sameProgress(e.value, b[e.key]));
  }
  return a == b;
}

/// Merge by word, chapter, language, day, level and record. A missing key
/// after a common snapshot is a deletion, not an invitation to re-add it.
ProgressMap mergeProgress(
  ProgressMap? base,
  ProgressMap local,
  ProgressMap remote,
) {
  dynamic merge(
    List<String> path,
    dynamic previous,
    dynamic here,
    dynamic there,
  ) {
    if (sameProgress(here, there)) return here;
    if (sameProgress(here, previous)) return there;
    if (sameProgress(there, previous)) return here;
    if (path.length == 1 && path.first == 'daily') {
      final l = _map(here), r = _map(there);
      final ld = l['day'] ?? -1, rd = r['day'] ?? -1;
      if (ld != rd) return ld > rd ? l : r;
      final lm = (l['moves'] as List?)?.length ?? 0,
          rm = (r['moves'] as List?)?.length ?? 0;
      return lm > rm ? l : r;
    }
    // Each journal entry is an atomic event. If two devices changed the
    // same entry while offline, retain both complete versions, never splice
    // the text of one into the other one's answers or mood.
    if (path.length == 2 && path[0] == 'organizer' && path[1] == 'diaryV6') {
      final old = _map(previous), left = _map(here), right = _map(there);
      final result = <String, dynamic>{};
      for (final id in {...left.keys, ...right.keys}) {
        final l = left[id], r = right[id], b = old[id];
        if (sameProgress(l, b)) {
          if (r != null) result[id] = r;
        } else if (sameProgress(r, b) || sameProgress(l, r)) {
          if (l != null) result[id] = l;
        } else if (l == null || r == null) {
          // An explicit edit concurrent with deletion remains recoverable.
          result[id] = l ?? r;
        } else {
          // A visibility change on one device must also cover a concurrent
          // revision on another device. Never surface a conflicting hidden
          // version as a new public entry in the weekly review.
          final hide = _map(l)['hidden'] == true || _map(r)['hidden'] == true;
          final localRow = _map(l), remoteRow = _map(r);
          if (hide) {
            localRow['hidden'] = true;
            remoteRow['hidden'] = true;
          }
          result[id] = remoteRow;
          ProgressMap content(dynamic row) => _map(row)
            ..remove('hidden')
            ..remove('revisionId');
          if (sameProgress(content(localRow), content(remoteRow)) ||
              sameProgress(content(localRow), content(b))) {
            continue;
          }
          if (sameProgress(content(remoteRow), content(b))) {
            result[id] = localRow;
            continue;
          }
          final change = localRow['revisionId'];
          final fork = '${id}_${change ?? 'copy'}';
          result[fork] = localRow;
        }
      }
      return result;
    }
    if (path.length == 5 && path[0] == 'organizer' && path[1] == 'atlasV6') {
      if (path[3] == 'records' && here is Map && there is Map) {
        // Keep interval, last review and due date from the same answer.
        final l = _map(here), r = _map(there), b = _map(previous);
        final latest = (l['rounds'] as int? ?? 0) > (r['rounds'] as int? ?? 0)
            ? l
            : r;
        return {
          ...latest,
          'saved': l['saved'] != b['saved'] ? l['saved'] : r['saved'],
        };
      }
      if (path[3] == 'books' && here is Map && there is Map) {
        return {
          'pos': max(here['pos'] as int? ?? 0, there['pos'] as int? ?? 0),
          'done': here['done'] == true || there['done'] == true,
        };
      }
    }
    if (here is Map && there is Map) {
      final old = _map(previous), out = <String, dynamic>{};
      for (final k in <String>{
        ...there.keys.cast<String>(),
        ...here.keys.cast<String>(),
      }) {
        final next = merge([...path, k], old[k], here[k], there[k]);
        if (next != null) out[k] = next;
      }
      return out;
    }
    if (here is int && there is int) {
      if (path.first == 'best') {
        final lower = RegExp(
          r'^(circuit_|pairs_|ricochet_|reflex|mines|sudoku)',
        ).hasMatch(path.last);
        return lower ? min(here, there) : max(here, there);
      }
      if (path.contains('scores') ||
          path.contains('history') ||
          const [
            'xp',
            'hits',
            'attempts',
            'coins',
            'stage',
            'reward',
            'step',
            'correct',
          ].contains(path.last)) {
        return max(here, there);
      }
    }
    // Concurrent preferences (theme, selected lesson, language) converge on the
    // server's choice. A first-time empty device cannot reset it.
    return there ?? here;
  }

  final result =
      jsonDecode(jsonEncode(merge([], base, local, remote))) as ProgressMap;
  for (final lang in ['en', 'es']) {
    final group = _map(_map(result['academy'])[lang]);
    for (final level in ['basic', 'medium', 'hard']) {
      final track = _map(group[level]);
      final scores = _map(track['scores']);
      final drafts = track['drafts'];
      if (drafts is Map) {
        for (final id in scores.keys) {
          final old = _map(
            _map(_map(_map(base?['academy'])[lang])[level])['scores'],
          );
          if (base != null && !old.containsKey(id)) drafts.remove(id);
        }
      }
    }
  }
  return result;
}

class ProgressStore {
  final int user;
  ProgressStore(this.user);
  String get _key => 'progressBase::u$user';
  ProgressMap? get base => LocalStore.readMap(_key);
  static const _keys = {
    'academy': 'academy',
    'reading': 'reading',
    'practice': 'practice',
    'organizer': 'organizer',
    'theme': 'app::theme',
    'best': 'games::best',
    'daily': 'games::word-day',
    'stars': 'games::stars',
    'en': 'study::en',
    'es': 'study::es',
  };
  String _localKey(String k) => '$k::u$user';

  ProgressMap snapshot() {
    final data = <String, dynamic>{};
    for (final e in _keys.entries) {
      final key = _localKey(e.value);
      if (e.key == 'en' || e.key == 'es') {
        final rows = LocalStore.readList(key);
        if (rows != null) {
          data[e.key] = <String, dynamic>{
            for (final w in rows)
              if (w['word'] is String && w['meaning'] is String)
                w['word']: {
                  'word': w['word'],
                  'meaning': w['meaning'],
                  'missed': w['missed'] == true,
                },
          };
        }
      } else {
        final item = LocalStore.readMap(key);
        if (item == null) continue;
        if (e.key == 'stars') {
          data[e.key] = <String, dynamic>{
            for (final v
                in (item['titles'] as List? ?? const []).whereType<String>())
              v: true,
          };
        } else {
          data[e.key] = item;
        }
      }
    }
    return data;
  }

  Future<bool> install(
    ProgressMap before,
    ProgressMap merged,
    int revision,
    bool Function() current,
  ) async {
    bool changed = false;
    try {
      for (final e in _keys.entries) {
        if (!current()) return false;
        final value = merged[e.key];
        if (value == null || sameProgress(before[e.key], value)) continue;
        if (!sameProgress(snapshot()[e.key], before[e.key])) return false;
        final key = _localKey(e.value);
        if (e.key == 'en' || e.key == 'es') {
          await LocalStore.writeList(
            key,
            _map(value).values.toList(),
            installing: true,
          );
        } else {
          await LocalStore.writeMap(
            key,
            e.key == 'stars'
                ? {'titles': _map(value).keys.toList()}
                : _map(value),
            requireSuccess: true,
            installing: true,
          );
        }
        changed = true;
      }
      if (!current() || !sameProgress(snapshot(), merged)) return false;
      final old = base;
      if (old?['revision'] != revision ||
          !sameProgress(old?['document'], merged)) {
        await LocalStore.writeMap(_key, {
          'revision': revision,
          'document': merged,
        }, requireSuccess: true);
      }
      return true;
    } finally {
      if (changed && current()) LocalStore.progressInstalled.value++;
    }
  }
}
