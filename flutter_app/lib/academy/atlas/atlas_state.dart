import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/life_store.dart';
import 'library.dart';

part 'atlas_backup.dart';

typedef _Map = Map<String, dynamic>;
_Map _map(Object? v) => v is _Map ? v : {};
_Map _clone(_Map v) => jsonDecode(jsonEncode(v)) as _Map;
String atlasNormalize(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'\s+'), ' ');
String _key(String term, String meaning) =>
    jsonEncode([atlasNormalize(term), atlasNormalize(meaning)]);
String _date(DateTime d) => d.toIso8601String().split('T').first;

/// A language and an account are bound for the lifetime of a lesson. We always
/// edit the newest snapshot so changes to other words from a second client survive.
class AtlasState extends ChangeNotifier {
  AtlasState(
    this.lang,
    this.level, {
    this.clock = DateTime.now,
    this.memory = false,
  }) : owner = LifeStore.user {
    if (!memory) {
      _local = LifeStore.atlas;
      LifeStore.changed.addListener(_refresh);
    }
  }
  final String lang;
  final int level;
  final DateTime Function() clock;
  final bool memory;
  final int? owner;
  _Map _local = {};
  bool _closed = false;
  bool get active => memory || (owner != null && LifeStore.user == owner);
  bool failed = false;
  int _stamp = 0;
  _Map get _root => active ? _local : {};
  _Map get _row => _map(_root[lang]);
  _Map _group(String group) => _map(_row[group]);
  void _refresh() {
    if (!memory) _local = active ? LifeStore.atlas : {};
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    if (!memory) LifeStore.changed.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _save(_Map root) async {
    if (!active) return;
    if (memory) {
      _local = root;
      _refresh();
      return;
    }
    final ticket = ++_stamp;
    _local = root;
    try {
      final write = LifeStore.saveAtlas(owner!, root);
      if (!_closed) notifyListeners();
      await write;
      if (ticket == _stamp && failed) {
        failed = false;
        _refresh();
      }
    } catch (_) {
      if (ticket == _stamp) {
        failed = true;
        if (!_closed) notifyListeners();
      }
    }
  }

  void retry() => unawaited(_save(_root));
  void _change(void Function(_Map row) mutate) {
    if (!active) return;
    final doc = _clone(!memory && !failed ? LifeStore.atlas : _root);
    final row = _map(doc[lang]);
    for (final k in ['custom', 'sets', 'days', 'books', 'records']) {
      row[k] = _map(row[k]);
    }
    mutate(row);
    doc[lang] = row;
    unawaited(_save(doc));
  }

  List<AtlasWord> get words => [
    for (final e in _group('custom').entries.toList().reversed)
      if (e.value is Map &&
          e.value['term'] is String &&
          e.value['meaning'] is String)
        AtlasWord(
          id: e.key,
          term: e.value['term'],
          meaning: e.value['meaning'],
          n: -1,
          l: e.value['l'] is int ? e.value['l'] : 0,
        ),
    ...atlasWords(lang),
  ];
  List<AtlasWord> topicWords(int n, {bool allLevels = false}) => atlasWords(
    lang,
  ).where((w) => w.n == n && (allLevels || w.l == level)).toList();
  AtlasWord? byId(String id) => words.where((w) => w.id == id).firstOrNull;
  _Map _record(String id) => _map(_group('records')[id]);
  bool isPinned(String id) => _record(id)['saved'] == true;
  bool known(String id) => (_record(id)['stage'] ?? 0) > 0;
  String dueDate(String id) => _record(id)['due'] as String? ?? '';
  String day([int offset = 0]) {
    final d = clock();
    return _date(DateTime(d.year, d.month, d.day + offset));
  }

  bool due(String id) =>
      dueDate(id).isNotEmpty && dueDate(id).compareTo(day()) <= 0;
  int count([int offset = 0]) => _map(_group('days')[day(offset)]).length;
  int get todayCount => count();
  int get goal => _row['goal'] ?? 6;
  void setGoal(int amount) => _change((r) => r['goal'] = amount.clamp(1, 30));
  int get focus => _row['focus'] ?? 0;
  int? get lastRead => _row['lastRead'];
  void selectTopic(int n) => _change((r) => r['focus'] = n);
  int position(int n) => _map(_group('books')['$n'])['pos'] ?? 0;
  bool done(int n) => _map(_group('books')['$n'])['done'] == true;
  void saveBook(int n, int pos, {bool done = false}) => _change((r) {
    r['lastRead'] = n;
    r['books']['$n'] = {
      'pos': pos.clamp(0, atlasStory(lang, n).lines.length),
      'done': done || this.done(n),
    };
  });
  _Map _fresh() => {
    'saved': true,
    'rounds': 0,
    'stage': 0,
    'due': day(),
    'last': '',
  };
  void pin(String id) {
    if (byId(id) == null) return;
    _change((r) {
      final rec = _record(id);
      if (rec['saved'] == true && (rec['rounds'] ?? 0) == 0) {
        r['records'].remove(id);
        return;
      }
      r['records'][id] = {..._fresh(), ...rec, 'saved': rec['saved'] != true};
    });
  }

  static const steps = [1, 3, 7, 14, 30, 60, 90];
  void mark(String id, bool correct) {
    if (byId(id) == null) return;
    _change((r) {
      final today = day();
      final rec = {..._fresh(), 'saved': false, ..._record(id)};
      rec['rounds']++;
      (r['days'][today] ??= <String, dynamic>{})[id] = true;
      if (!correct) {
        rec.addAll({'stage': 0, 'due': today, 'last': ''});
      } else if (rec['last'] != today &&
          (rec['due'] as String).compareTo(today) <= 0) {
        final stage = ((rec['stage'] as int) + 1).clamp(1, steps.length);
        rec.addAll({
          'stage': stage,
          'due': day(steps[stage - 1]),
          'last': today,
        });
      }
      r['records'][id] = rec;
    });
  }

  List<AtlasWord> get review =>
      words.where((w) => due(w.id)).toList()
        ..sort((a, b) => dueDate(a.id).compareTo(dueDate(b.id)));
  Map<String, String> get sets => {
    for (final e in _group('sets').entries) e.key: e.value['name'],
  };
  Set<String> members(String id) =>
      _map(_map(_group('sets')[id])['ids']).keys.toSet();
  void deleteSet(String id) => _change((r) => r['sets'].remove(id));
  void deleteWord(String id) {
    if (!_group('custom').containsKey(id)) return;
    _change((r) {
      r['custom'].remove(id);
      r['records'].remove(id);
      for (final group in r['sets'].values) {
        group['ids'].remove(id);
      }
      for (final bucket in r['days'].values) {
        bucket.remove(id);
      }
    });
  }

  String saveWord(String term, String meaning, {String? id}) {
    term = term.trim();
    meaning = meaning.trim();
    if (term.isEmpty ||
        meaning.isEmpty ||
        term.length > 80 ||
        meaning.length > 150) {
      throw const FormatException('Укажи слово и перевод.');
    }
    if (id != null && !_group('custom').containsKey(id)) {
      throw const FormatException('Это слово уже удалено.');
    }
    final same = words
        .where(
          (w) => w.id != id && _key(w.term, w.meaning) == _key(term, meaning),
        )
        .firstOrNull;
    if (same != null) {
      if (id != null) {
        throw const FormatException('Это слово с таким переводом уже есть.');
      }
      if (!isPinned(same.id)) pin(same.id);
      return same.id;
    }
    if (id == null && _group('custom').length >= 5000) {
      throw const FormatException('В словаре уже 5000 своих слов.');
    }
    final key = id ?? LifeStore.newId();
    final old = byId(key);
    if (term == old?.term && meaning == old?.meaning) return key;
    _change((r) {
      r['custom'][key] = {
        'term': term,
        'meaning': meaning,
        'l': old?.l ?? level,
      };
      r['records'][key] = _fresh();
    });
    return key;
  }

  String importSet(String name, String text) {
    name = name.trim();
    if (name.isEmpty || name.length > 42) {
      throw const FormatException(
        'Название набора должно содержать от 1 до 42 знаков.',
      );
    }
    final match = sets.entries
        .where((e) => atlasNormalize(e.value) == atlasNormalize(name))
        .firstOrNull
        ?.key;
    if (match == null && sets.length >= 100) {
      throw const FormatException('Достигнут лимит в 100 наборов.');
    }
    final id = match ?? LifeStore.newId();
    final lines = LineSplitter.split(text).toList();
    final size = lines.where((s) => s.trim().isNotEmpty).length;
    if (size < 1 || size > 100) {
      throw const FormatException(
        'Укажи от 1 до 100 пар, каждую с новой строки.',
      );
    }
    final deck = {for (final w in words) _key(w.term, w.meaning): w.id};
    final adding = <_Map>[];
    final ids = <String>{...members(id)};
    final sep = RegExp(r'^(.+?)(?:\t|=|[—–]|\s+-\s+)(.+)$');
    for (final (i, line) in lines.indexed) {
      if (line.trim().isEmpty) continue;
      final entry = sep.firstMatch(line);
      final term = entry?[1]?.trim() ?? '', meaning = entry?[2]?.trim() ?? '';
      if (term.isEmpty ||
          meaning.isEmpty ||
          term.length > 80 ||
          meaning.length > 150) {
        throw FormatException(
          'Проверь строку ${i + 1}. Слово до 80 знаков, перевод до 150. Раздели их тире.',
        );
      }
      final k = _key(term, meaning);
      if (!deck.containsKey(k)) {
        deck[k] = LifeStore.newId();
        adding.add({
          'id': deck[k],
          'term': term,
          'meaning': meaning,
          'l': level,
        });
      }
      ids.add(deck[k]!);
    }
    if (_group('custom').length + adding.length > 5000) {
      throw const FormatException('В словаре может быть до 5000 своих слов.');
    }
    _change((r) {
      for (final word in adding) {
        final wordId = word.remove('id');
        r['custom'][wordId] = word;
      }
      for (final wordId in ids) {
        (r['records'][wordId] ??= _fresh())['saved'] = true;
      }
      r['sets'][id] = {
        'name': name,
        'ids': {for (final entry in ids) entry: true},
      };
    });
    return id;
  }

  String toBackup() => _export(this);
  Future<void> restore(AtlasBackup copy) => _save(copy._data);
}
