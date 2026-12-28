import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import '../core/local_store.dart';
import '../learning/lesson.dart' show Lesson;
import 'course.dart';
import 'models.dart';
import 'topic_words.dart';

typedef _Json = Map<String, dynamic>;
_Json _map(dynamic raw) => raw is _Json ? raw : {};
int _num(dynamic value, [int fallback = 0]) => value is int && value >= 0 ? value : fallback;
int _day(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
const intervals = [1, 3, 7, 14, 30];
const gearNames = ['Без аксессуара', 'Очки', 'Наушники', 'Корона'];
const prices = [0, 10, 25, 50];

class Recall {
  final String id;
  final StudyWord term;
  final int due, stage;
  final bool missed;
  final int? lesson;
  const Recall(this.id, this.term, this.due, this.stage, this.missed, this.lesson);
  bool get film => id.startsWith('movie/');
  String get origin => film
      ? term.scene?.label ?? 'Из плеера'
      : lesson == null
      ? 'Тест слов'
      : chapterTitles[lesson! ~/ 5];
}

class Checkpoint {
  final int step, correct;
  final Set<int> missed;
  const Checkpoint(this.step, this.correct, this.missed);
  factory Checkpoint.from(Map<String, dynamic> data) {
    final step = _num(data['step']).clamp(0, 7);
    return Checkpoint(step, min(step, _num(data['correct'])), {
      if (data['missed'] is List)
        for (final i in data['missed'] as List)
          if (i is int && i >= 0 && i < lessonCount) i,
    });
  }
}

/// Local civil dates keep streaks independent of time of day and DST.
class Academy extends ChangeNotifier {
  final DateTime Function() clock;
  int? _user;
  _Json _data = {};
  Timer? _midnight;
  bool _alive = true;
  bool failed = false;
  List<StudyWord> _saved = [];
  int get savedCount => _saved.length;
  List<Recall> get movieReview {
    final all = deck.where((e) => e.film).toList()
      ..sort((a, b) => (b.term.scene?.savedAt ?? 0).compareTo(a.term.scene?.savedAt ?? 0));
    final latest = all.firstOrNull?.term.scene;
    return all.where((e) => latest == null || e.term.scene?.source == latest.source).take(5).toList();
  }

  List<Recall>? _deck;
  int? _deckDay;
  int _due = 0;
  int get dueCount {
    _deckFor(today);
    return _due;
  }

  final _missed = <String>{};
  Academy(int? user, {this.clock = DateTime.now}) {
    open(user);
    Lesson.bankRevision.addListener(_reloadBank);
    LocalStore.progressInstalled.addListener(_reloadProgress);
  }

  void _reloadProgress() {
    if (_user == null || !_alive) return;
    _data = LocalStore.readMap(_key) ?? {};
    _reloadBank();
  }

  String get _key => 'academy::u$_user';
  int get today => _day(clock());
  void open(int? uid) {
    if (uid == _user) return;
    _user = uid;
    _data = uid == null ? {} : LocalStore.readMap(_key) ?? {};
    failed = false;
    _reloadBank();
  }

  void _reloadBank() {
    _deck = null;
    _missed.clear();
    _saved = [];
    if (_user != null) {
      final contextByWord = Lesson.scenes(_user!, language);
      for (final row in Lesson.bank(_user!, language).reversed) {
        final word = row['word'], meaning = row['meaning'];
        if (word is! String || meaning is! String || word.trim().isEmpty || meaning.trim().isEmpty) continue;
        final scene = contextByWord[word];
        _saved.add(StudyWord(word, meaning, scene?.quote ?? '', scene));
        if (row['missed'] == true) _missed.add(word);
      }
    }
    notifyListeners();
  }

  void watchDay() {
    _midnight?.cancel();
    final now = clock();
    _midnight = Timer(DateTime(now.year, now.month, now.day + 1).difference(now), () {
      notifyListeners();
      watchDay();
    });
  }

  StudyLanguage get language => _data['language'] == 'es' ? StudyLanguage.es : StudyLanguage.en;
  _Json _group(_Json parent, String key) {
    final child = _map(parent[key]);
    parent[key] = child;
    return child;
  }

  _Json get _lang => _group(_data, language.name);
  SkillLevel get level => levelOf(language);
  SkillLevel levelOf(StudyLanguage lang) =>
      SkillLevel.values.where((l) => l.name == _map(_data[lang.name])['level']).firstOrNull ??
      (lang == StudyLanguage.en ? SkillLevel.medium : SkillLevel.basic);
  bool completed(StudyLanguage lang, SkillLevel level, int index) =>
      _map(_map(_map(_data[lang.name])[level.name])['scores']).containsKey('$index');
  _Json _path(SkillLevel l) => _group(_lang, l.name);
  _Json get _track => _path(level);
  _Json get _scores => _group(_track, 'scores');
  _Json get _drafts => _group(_track, 'drafts');
  _Json get _history => _group(_lang, 'history');
  _Json get _reviews => _group(_lang, 'reviews');

  Future<void> _write({bool requiredSave = false}) async {
    final uid = _user;
    if (uid == null) return;
    notifyListeners();
    try {
      await LocalStore.writeMap(_key, _data, requireSuccess: true);
      if (_alive && uid == _user && failed) {
        failed = false;
        notifyListeners();
      }
    } catch (_) {
      if (_alive && uid == _user) {
        failed = true;
        notifyListeners();
      }
      if (requiredSave) rethrow;
    }
  }

  void retry() => unawaited(_write());
  void selectLanguage(StudyLanguage lang) {
    if (language == lang) return;
    _data['language'] = lang.name;
    _reloadBank();
    unawaited(_write());
  }

  void selectLevel(SkillLevel l) {
    if (l == level) return;
    _lang['level'] = l.name;
    _deck = null;
    unawaited(_write());
  }

  int count(SkillLevel l) => _map(_path(l)['scores']).length;
  int get done => _scores.length;
  int get xp => _num(_lang['xp']);
  int get coins => _num(_lang['coins']);
  int get accessory => _num(_lang['gear']).clamp(0, 3);
  bool owned(int i) => i == 0 || _group(_lang, 'owned')['$i'] == true;
  void wear(int i) {
    if (!owned(i)) {
      if (coins < prices[i]) return;
      _lang['coins'] = coins - prices[i];
      _group(_lang, 'owned')['$i'] = true;
    }
    _lang['gear'] = i;
    unawaited(_write());
  }

  int get streak {
    var day = today;
    if (activity(day) == 0) day--;
    var result = 0;
    while (activity(day) > 0) {
      result++;
      day--;
    }
    return result;
  }

  int get longest {
    final days = _history.keys.map(int.tryParse).whereType<int>().toList()..sort();
    int best = 0, run = 0, previous = -2;
    for (final d in days) {
      run = d == previous + 1 ? run + 1 : 1;
      previous = d;
      best = max(best, run);
    }
    return best;
  }

  int activity(int day) => _num(_history['$day']);
  void corrected(int index) {
    final key = '${level.name}/$index';
    final review = _map(_reviews[key]);
    if (review['missed'] != true) return;
    review.addAll({'due': today + 1, 'stage': 1, 'missed': false});
    _deck = null;
    unawaited(_write());
  }

  int get attempts => _num(_lang['attempts']);
  int get hits => _num(_lang['hits']);
  int? score(int i) => _scores['$i'] as int?;
  int chapterCount(int ch) => List.generate(5, (i) => ch * 5 + i).where((i) => score(i) != null).length;
  int get cards => List.generate(12, (i) => i).where((i) => chapterCount(i) == 5).length;
  int get position => _num(_track['next']).clamp(0, lessonCount - 1);
  Checkpoint draft(int i) => Checkpoint.from(_map(_drafts['$i']));
  void resumeAt(int i) {
    _track['next'] = i;
    unawaited(_write());
  }

  void checkpoint(int i, int step, int correct, Set<int> missed) {
    _track['next'] = i;
    _drafts['$i'] = {'step': step, 'correct': correct, 'missed': missed.toList()};
    unawaited(_write());
  }

  void _reward(int points, int money, int hits, int total) {
    _lang['xp'] = xp + points;
    _lang['coins'] = coins + money;
    _lang['hits'] = this.hits + hits;
    _lang['attempts'] = attempts + total;
    _history['$today'] = activity(today) + 1;
  }

  Future<int> finish(int i, int correct, int total, Set<int> missed) async {
    final owner = _user;
    final before = jsonEncode(_data);
    final last = score(i);
    final percent = (correct * 100 / total).round();
    final points = last == null ? 10 + correct * 2 + (i % 5 == 4 ? 10 : 0) : 0;
    _reward(points, last == null ? (i % 5 == 4 ? 10 : 5) : 0, correct, total);
    _scores['$i'] = max(last ?? 0, percent);
    _drafts.remove('$i');
    int next = (i + 1) % lessonCount;
    if (done < lessonCount) {
      for (var n = 0; n < lessonCount && score(next) != null; n++) {
        next = (next + 1) % lessonCount;
      }
    }
    _track['next'] = next;
    for (final index in {i, ...missed}) {
      final key = '${level.name}/$index';
      if (missed.contains(index)) {
        _reviews[key] = {'due': today, 'missed': true, 'reward': _map(_reviews[key])['reward']};
      } else {
        _reviews.putIfAbsent(key, () => {'stage': 1, 'due': today + 1});
      }
    }
    _deck = null;
    try {
      await _write(requiredSave: true);
    } catch (_) {
      if (_alive && _user == owner) {
        _data = jsonDecode(before) as _Json;
        _reloadBank();
      }
      rethrow;
    }
    return points;
  }

  _Json _test(int chapter) => _group(_group(_track, 'tests'), '$chapter');

  Map<String, bool> testResults(int chapter) => {
    for (final row in _test(chapter).entries)
      if (row.value is bool && topicWords.containsKey(row.key)) row.key: row.value as bool,
  };

  Future<void> testWord(int chapter, TopicWord word, bool right) async {
    if (_test(chapter).containsKey(word.id)) return;
    _test(chapter)[word.id] = right;
    final key = 'topic/${word.id}';
    final old = _map(_reviews[key]);
    if (!right) {
      _reviews[key] = {'missed': true, 'due': today, 'reward': old['reward']};
    } else if (old['missed'] == true) {
      _reviews[key] = {'missed': false, 'due': today + 1, 'stage': 1, 'reward': old['reward']};
    }
    _deck = null;
    await _write();
  }

  Future<void> restartTest(int chapter) {
    _test(chapter).clear();
    return _write();
  }

  List<Recall> get deck => _deckFor(today);

  List<Recall> _deckFor(int day) {
    if (_deck != null && _deckDay == day) return _deck!;
    final lines = course(language, level);
    final reviews = _reviews;
    Recall item(String key, StudyWord term, int? index) {
      final data = _map(reviews[key]);
      final wrong = data['missed'] == true || key.startsWith('movie/') && _missed.contains(term.word);
      return Recall(key, term, wrong ? day : _num(data['due'], day), _num(data['stage']), wrong, index);
    }

    final all = [
      for (final w in _saved) item('movie/${w.word}', w, null),
      for (final key in reviews.keys)
        if (key.startsWith('topic/') && topicWords[key.substring(6)] != null)
          item(key, topicWords[key.substring(6)]!.term(language), null),
      for (int i = 0; i < lines.length; i++)
        if (reviews.containsKey('${level.name}/$i'))
          item('${level.name}/$i', StudyWord(lines[i].word, lines[i].meaning, lines[i].text), i),
    ];
    all.sort((a, b) => a.missed == b.missed ? a.due.compareTo(b.due) : (a.missed ? -1 : 1));
    _due = all.where((item) => item.due <= day).length;
    _deckDay = day;
    return _deck = List<Recall>.unmodifiable(all);
  }

  Future<int> recall(Recall item, bool correct) async {
    final uid = _user;
    if (uid == null) return 0;
    final record = _map(_reviews[item.id]);
    final paid = record['reward'] == today;
    final due = item.due <= today;
    final points = correct && due && !paid ? 3 : 0;
    _reward(points, 0, correct ? 1 : 0, 1);
    if (!correct || due) {
      final step = correct ? min(item.stage + 1, intervals.length) : 0;
      _reviews[item.id] = {
        'stage': step,
        'missed': !correct,
        'due': correct ? today + intervals[step - 1] : today,
        if (points > 0 || paid) 'reward': today,
      };
    }
    _deck = null;
    final save = _write();
    if (item.film) {
      try {
        await Lesson.markSaved(uid, language, item.term.word, correct);
      } catch (_) {
        if (_alive && uid == _user) {
          failed = true;
          notifyListeners();
        }
      }
    }
    await save;
    return points;
  }

  @override
  void dispose() {
    _alive = false;
    _midnight?.cancel();
    Lesson.bankRevision.removeListener(_reloadBank);
    LocalStore.progressInstalled.removeListener(_reloadProgress);
    super.dispose();
  }
}
