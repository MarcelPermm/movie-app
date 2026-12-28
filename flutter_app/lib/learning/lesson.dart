import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../core/local_store.dart';
import 'captions.dart';

enum StudyLanguage {
  en('Английский', 'английские'),
  es('Испанский', 'испанские');

  final String title, captions;
  const StudyLanguage(this.title, this.captions);
}

Map<String, String> _parseDictionary(List<String> docs) {
  final values = <String, String>{};
  for (final line in const LineSplitter().convert(docs.first)) {
    final row = line.split('\t');
    if (row.length < 2) continue;
    final gloss = row[1].replaceAll(RegExp(r'\s*\[\d+\]'), '');
    values[row.first] = gloss;
    for (final form in row.skip(2)) {
      values[form] = gloss;
    }
  }
  for (final line in const LineSplitter().convert(docs.last)) {
    final row = line.split('|');
    if (row.length != 2) continue;
    for (final key in row.first.split(' ')) {
      values[key] = row.last;
    }
  }
  return values;
}

class Lexicon {
  final StudyLanguage language;
  final Map<String, String> entries;
  const Lexicon(this.language, this.entries);
  static final _loaded = <StudyLanguage, Future<Lexicon>>{};
  static Future<Lexicon> load(StudyLanguage language) async {
    try {
      return await _loaded.putIfAbsent(language, () async {
        final texts = await Future.wait([
          for (final ext in ['tsv', 'txt']) rootBundle.loadString('assets/learn/${language.name}.$ext'),
        ]);
        return Lexicon(language, await compute(_parseDictionary, texts));
      });
    } catch (_) {
      _loaded.remove(language);
      rethrow;
    }
  }

  String? lookup(String token) {
    final s = normalized(token);
    final exact = entries[s];
    if (exact != null) return exact;
    if (s.length < 3) return null;
    final bases = <String>[];
    if (language == StudyLanguage.en) {
      if (s.endsWith("'s")) bases.add(s.substring(0, s.length - 2));
      if (s.endsWith('ies') || s.endsWith('ied')) bases.add('${s.substring(0, s.length - 3)}y');
      for (final suffix in ['ing', 'ed', 'es', 's']) {
        if (!s.endsWith(suffix) || s.length < suffix.length + 2) continue;
        final stem = s.substring(0, s.length - suffix.length);
        bases.addAll([stem, '${stem}e']);
        if (stem.endsWith(stem[stem.length - 2] * 2)) bases.add(stem.substring(0, stem.length - 1));
      }
    } else {
      if (s.endsWith('s')) bases.add(s.substring(0, s.length - 1));
      if (s.endsWith('es')) bases.add(s.substring(0, s.length - 2));
      if (s.endsWith('as')) bases.add('${s.substring(0, s.length - 2)}o');
      if (s.endsWith('a')) bases.add('${s.substring(0, s.length - 1)}o');
      for (final endings in const {
        'ar': [
          'ando',
          'aron',
          'amos',
          'aban',
          'abas',
          'aba',
          'aste',
          'ado',
          'áis',
          'an',
          'as',
          'ó',
          'é',
          'a',
          'o',
        ],
        'er': ['iendo', 'ieron', 'emos', 'iste', 'ían', 'ido', 'éis', 'es', 'en', 'ió', 'ía', 'í', 'e', 'o'],
        'ir': ['iendo', 'ieron', 'imos', 'iste', 'ían', 'ido', 'ís', 'es', 'en', 'ió', 'ía', 'í', 'e', 'o'],
      }.entries) {
        for (final end in endings.value) {
          if (s.endsWith(end) && s.length >= end.length + 2) {
            bases.add(s.substring(0, s.length - end.length) + endings.key);
          }
        }
      }
    }
    for (final base in bases) {
      if (entries.containsKey(base)) return entries[base];
    }
    return null;
  }
}

/// Only the line a learner keeps, never the subtitle file or a playback URL.
class WordScene {
  final String title, quote;
  final String? seekSource;
  final int? movieId, season, episode, ms;
  final int savedAt;
  const WordScene({
    required this.title,
    required this.quote,
    required this.savedAt,
    this.movieId,
    this.season,
    this.episode,
    this.ms,
    this.seekSource,
  });
  static WordScene? read(dynamic value) {
    if (value is! Map || value['title'] is! String || value['quote'] is! String) return null;
    int? number(String k) => value[k] is int && value[k] >= 0 ? value[k] as int : null;
    return WordScene(
      title: value['title'],
      quote: value['quote'],
      savedAt: number('at') ?? 0,
      movieId: number('id'),
      season: number('season'),
      episode: number('episode'),
      ms: number('ms'),
      seekSource: value['seek'] is String ? value['seek'] : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'title': String.fromCharCodes(title.runes.take(150)),
    'quote': String.fromCharCodes(quote.runes.take(320)),
    'at': savedAt,
    if (movieId != null) 'id': movieId,
    if (season != null) 'season': season,
    if (episode != null) 'episode': episode,
    if (ms != null) 'ms': ms,
    if (seekSource != null) 'seek': seekSource,
  };
  String get source => [title, if (season != null && episode != null) 'С$season · Э$episode'].join(' · ');
  String get label =>
      ms == null ? source : '$source · ${ms! ~/ 60000}:${(ms! ~/ 1000 % 60).toString().padLeft(2, '0')}';
}

class StudyWord {
  final String word, meaning, example;
  final WordScene? scene;
  const StudyWord(this.word, this.meaning, [this.example = '', this.scene]);
  String get answer => meaning.split(' · ').first;
}

class Question {
  final StudyWord term;
  final List<String> choices;
  const Question(this.term, this.choices);
}

List<Question> questions(Iterable<StudyWord> terms, {Random? random}) {
  final rng = random ?? Random();
  final all = terms.toList();
  final result = <Question>[];
  for (final word in all.take(5)) {
    final answers = <String>{};
    final other = all.map((x) => x.answer).toList()..shuffle(rng);
    final spares = [
      'решение',
      'предупреждение',
      'поблизости',
      'оставаться',
      'разговор',
      'окно',
      'путешествие',
      'забывать',
      'внезапно',
      'встреча',
      'открывать',
      'будущее',
    ]..shuffle(rng);
    final matches = word.meaning.split(RegExp(r'[,·]')).map((s) => s.trim()).toSet();
    for (final distractor in [...other, ...spares]) {
      if (distractor.split(',').any((v) => matches.contains(v.trim()))) continue;
      answers.add(distractor);
      if (answers.length == 3) break;
    }
    result.add(Question(word, [word.answer, ...answers]..shuffle(rng)));
  }
  return result;
}

/// Словарь разделён по аккаунту и языку. Реплики остаются в памяти текущей серии.
class Lesson extends ChangeNotifier {
  static final bankRevision = ValueNotifier<int>(0);
  static String bankKey(int user, StudyLanguage lang) => 'study::${lang.name}::u$user';
  static List<Map<String, dynamic>> bank(int user, StudyLanguage lang) =>
      LocalStore.readList(bankKey(user, lang)) ?? [];
  static Map<String, WordScene> scenes(int user, StudyLanguage lang) {
    final rows = LocalStore.readMap('practice::u$user')?['scenes_${lang.name}'];
    if (rows is! Map) return {};
    return {for (final entry in rows.entries) entry.key as String: ?WordScene.read(entry.value)};
  }

  static Future<void> markSaved(int user, StudyLanguage lang, String word, bool correct) async {
    final rows = bank(user, lang);
    final match = rows.where((r) => r['word'] == word).firstOrNull;
    if (match == null || match['missed'] == !correct) return;
    match['missed'] = !correct;
    await LocalStore.writeList(bankKey(user, lang), rows);
    bankRevision.value++;
  }

  final int user;
  WordScene? Function(String line)? currentScene;
  Lesson(this.user) {
    LocalStore.progressInstalled.addListener(_installed);
  }
  void _installed() {
    if (_disposed) return;
    _readBank();
    notifyListeners();
  }

  StudyLanguage language = StudyLanguage.en;
  Lexicon? lexicon;
  bool loading = false, failed = false;
  final _bank = <String, StudyWord>{};
  final _touched = <String, StudyWord>{};
  final _seen = <String, StudyWord>{};
  final _missed = <String>{};
  bool finished = false;
  bool _disposed = false;
  int _version = 0;
  String get _key => bankKey(user, language);
  List<StudyWord> get saved => _bank.values.toList().reversed.toList();
  bool isSaved(String token) => _bank.containsKey(normalized(token));
  bool missed(String token) => _missed.contains(normalized(token));
  int get count => min(5, _seen.length);
  void resetEpisode() {
    _touched.clear();
    _seen.clear();
    finished = false;
  }

  Future<void> select(StudyLanguage lang) async {
    final v = ++_version;
    language = lang;
    resetEpisode();
    loading = true;
    failed = false;
    lexicon = null;
    _readBank();
    notifyListeners();
    try {
      final result = await Lexicon.load(lang);
      if (!_disposed && _version == v) lexicon = result;
    } catch (_) {
      if (!_disposed && _version == v) failed = true;
    }
    if (!_disposed && _version == v) {
      loading = false;
      notifyListeners();
    }
  }

  void _readBank() {
    _bank.clear();
    _missed.clear();
    final contextByWord = scenes(user, language);
    for (final row in bank(user, language)) {
      final word = row['word'], meaning = row['meaning'];
      if (word is String && meaning is String) {
        final scene = contextByWord[word];
        _bank[word] = StudyWord(word, meaning, scene?.quote ?? '', scene);
        if (row['missed'] == true) _missed.add(word);
      }
    }
  }

  StudyWord? term(String token, String line) {
    final key = normalized(token);
    final text = _bank[key]?.meaning ?? lexicon?.lookup(key);
    return text == null ? null : StudyWord(key, text, line, currentScene?.call(line));
  }

  void observe(String line) {
    if (_seen.length >= 1000) return;
    for (final m in wordPattern.allMatches(line)) {
      final t = term(m[0]!, line);
      if (t != null && t.word.length > 3) _seen.putIfAbsent(t.word, () => t);
    }
  }

  void focus(StudyWord w) {
    _touched[w.word] = w;
    _seen[w.word] = w;
  }

  void toggle(StudyWord w) {
    if (_bank.remove(w.word) == null) {
      focus(w);
      _bank[w.word] = w;
    } else {
      _missed.remove(w.word);
    }
    _save();
  }

  void translate(StudyWord word) {
    final scene = currentScene?.call(word.example);
    if (scene != null) word = StudyWord(word.word, word.meaning, word.example, scene);
    _bank[word.word] = word;
    focus(word);
    _save();
  }

  void record(StudyWord w, bool correct) {
    if (w.scene != null || _bank[w.word]?.scene == null) _bank[w.word] = w;
    if (correct) {
      _missed.remove(w.word);
    } else {
      _missed.add(w.word);
    }
    _save();
  }

  void _save() {
    final key = 'practice::u$user';
    final data = LocalStore.readMap(key) ?? <String, dynamic>{};
    final field = 'scenes_${language.name}';
    final selected = _bank.values.where((w) => w.scene != null).toList()
      ..sort((a, b) => b.scene!.savedAt.compareTo(a.scene!.savedAt));
    if (selected.isNotEmpty || data.containsKey(field)) {
      data[field] = {for (final w in selected.take(500)) w.word: w.scene!.toJson()};
      unawaited(LocalStore.writeMap(key, data));
    }
    unawaited(
      LocalStore.writeList(_key, [
        for (final e in _bank.values) {'word': e.word, 'meaning': e.meaning, 'missed': missed(e.word)},
      ]).then((_) => bankRevision.value++),
    );
    notifyListeners();
  }

  List<Question> quiz({bool vocabulary = false}) {
    final pool = vocabulary ? _bank : _seen;
    final keys = pool.keys.toList()..shuffle();
    final ordered = <String>{
      if (!vocabulary) ..._touched.keys.where(_bank.containsKey).toList().reversed,
      if (!vocabulary) ..._touched.keys.toList().reversed,
      ...keys.where(_missed.contains),
      ...keys,
    };
    return questions(ordered.map((k) => pool[k]!));
  }

  @override
  void dispose() {
    LocalStore.progressInstalled.removeListener(_installed);
    _disposed = true;
    super.dispose();
  }
}
