part of 'atlas_state.dart';

/// Portable vocabulary-only exchange with the offline Studio V6 prototype.
/// The legacy Academy and the player have their own progress and aren't replaced.
class AtlasBackup {
  AtlasBackup._(this._data);
  final _Map _data;
  int get customCount =>
      ['en', 'es'].fold(0, (n, c) => n + _map(_data[c]['custom']).length);
  int get recordCount =>
      ['en', 'es'].fold(0, (n, c) => n + _map(_data[c]['records']).length);
  factory AtlasBackup.parse(String source) {
    if (utf8.encode(source).length > 5000000) {
      throw const FormatException('Выбери файл размером до 5 МБ.');
    }
    Never bad() => throw const FormatException(
      'Это не резервная копия курса V6 или файл повреждён.',
    );
    int number(dynamic value, int max) =>
        value is int && value >= 0 && value <= max ? value : bad();
    String text(dynamic value, int max) =>
        value is String && value.trim().isNotEmpty && value.length <= max
        ? value.trim()
        : bad();
    String date(dynamic value) {
      final s = text(value, 10);
      final parsed = DateTime.tryParse(s);
      if (parsed == null || s.length != 10 || _date(parsed) != s) bad();
      return s;
    }

    try {
      final doc = jsonDecode(source);
      if (doc is! _Map ||
          doc['version'] != 6 ||
          !['en', 'es'].contains(doc['language'])) {
        bad();
      }
      final result = <_Map>[];
      for (final c in ['en', 'es']) {
        final input = doc[c] as _Map;
        final custom = <String, dynamic>{},
            records = <String, dynamic>{},
            sets = <String, dynamic>{};
        final days = <String, dynamic>{}, books = <String, dynamic>{};
        final ids = {for (final w in atlasWords(c)) w.id: w.id};
        final rows = input['custom'] as List;
        if (rows.length > 5000) bad();
        for (final v in rows.reversed) {
          final legacy = v['id'] as String;
          if (!RegExp(r'^u[1-9]\d{0,7}$').hasMatch(legacy) ||
              ids.containsKey(legacy)) {
            bad();
          }
          final key = LifeStore.newId();
          ids[legacy] = key;
          custom[key] = {
            'term': text(v['term'], 80),
            'meaning': text(v['meaning'], 150),
            'l': number(v['l'], 2),
          };
        }
        final groups = (input['sets'] ?? []) as List;
        if (groups.length > 100) bad();
        for (final group in groups) {
          final keys = group['ids'] as List;
          if (keys.length > ids.length) bad();
          sets[LifeStore.newId()] = {
            'name': text(group['name'], 42),
            'ids': {for (final k in keys) (ids[k] ?? bad()): true},
          };
        }
        for (final entry in (input['records'] as _Map).entries) {
          final v = entry.value;
          if (v['saved'] is! bool) bad();
          records[ids[entry.key] ?? bad()] = {
            'stage': number(v['stage'], 7),
            'rounds': number(v['rounds'], 999999),
            'saved': v['saved'],
            'due': date(v['due']),
            'last': v['last'] == '' ? '' : date(v['last']),
          };
        }
        for (final entry in (input['days'] as _Map).entries) {
          days[date(entry.key)] = {
            for (final k in (entry.value as _Map).keys)
              if (ids[k] != null) ids[k]!: true,
          };
        }
        for (final entry in (input['books'] as _Map).entries) {
          final n = number(int.tryParse(entry.key), atlasTopics.length - 1);
          books['$n'] = {
            'pos': number(entry.value['pos'], atlasStory(c, n).lines.length),
            'done': entry.value['done'] == true,
          };
        }
        final goal = number(input['goal'], 30);
        if (goal < 1) bad();
        result.add({
          'focus': number(input['focus'], atlasTopics.length - 1),
          'lastRead': number(input['lastRead'], atlasTopics.length - 1),
          'goal': goal,
          'custom': custom,
          'records': records,
          'sets': sets,
          'books': books,
          'days': days,
        });
      }
      return AtlasBackup._({'en': result.first, 'es': result.last});
    } catch (_) {
      bad();
    }
  }
}

String _export(AtlasState state) {
  final backup = <String, dynamic>{'version': 6, 'language': state.lang};
  for (final c in ['en', 'es']) {
    final row = _map(state._root[c]);
    final words = _map(row['custom']);
    final ids = {for (final w in atlasWords(c)) w.id: w.id};
    int serial = 0;
    for (final key in words.keys) {
      ids[key] = 'u${++serial}';
    }
    List<String> portable(_Map entries) => [
      for (final k in entries.keys)
        if (ids[k] != null) ids[k]!,
    ];
    backup[c] = {
      'level': state.lang == c
          ? state.level
          : c == 'en'
          ? 1
          : 0,
      'goal': row['goal'] ?? 6,
      'focus': row['focus'] ?? 0,
      'lastRead': row['lastRead'] ?? 0,
      'serial': serial,
      'custom': [
        for (final entry in words.entries.toList().reversed)
          {..._map(entry.value), 'id': ids[entry.key], 'n': -1},
      ],
      'sets': [
        for (final group in _map(row['sets']).values)
          {'name': group['name'], 'ids': portable(_map(group['ids']))},
      ],
      'records': {
        for (final e in _map(row['records']).entries)
          if (ids[e.key] != null) ids[e.key]!: e.value,
      },
      'days': {
        for (final e in _map(row['days']).entries)
          e.key: {for (final id in portable(_map(e.value))) id: true},
      },
      'books': _map(row['books']),
      'episodes': {},
      'units': {},
    };
  }
  return jsonEncode(backup);
}
