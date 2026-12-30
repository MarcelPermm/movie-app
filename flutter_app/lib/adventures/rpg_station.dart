import '../academy/models.dart';
import '../core/local_store.dart';
import '../models/json.dart';
import '../models/notebook.dart';
import '../models/task.dart';

enum RadioSource {
  task('Задача', 'Ремонтник Витя', 'Карта кабеля'),
  lesson('Урок', 'Переводчица Лия', 'Слова на плёнке'),
  list('Список', 'Архивист Гриша', 'Конверт со штемпелем'),
  note('Заметка', 'Архивист Гриша', 'Конверт со штемпелем');

  const RadioSource(this.label, this.person, this.clue);
  final String label, person, clue;

  String line(int previous, {bool english = false}) => switch (this) {
    task => [
      'Слышишь щелчок? Кто-то отвечает с другой стороны стены.',
      'Второй провод шёл к городским часам.',
      'Питание есть. Дальше решай сам.',
    ][previous],
    lesson => [
      english ? 'The light is still here. Огонёк всё ещё здесь.' : 'La luz sigue aquí. Огонёк всё ещё здесь.',
      'Слышишь? Здесь говорят «вчера».',
      'Он просит перезвонить ему.',
    ][previous],
    list || note => [
      'У этой плёнки два разных года выпуска.',
      'На втором конверте совсем другой год.',
      'Смотри, на полях подпись ребёнка.',
    ][previous],
  };
}

/// Only stable ids, never an item title, score or free text, enter the story.
class RadioFact {
  const RadioFact(this.source, this.id, {this.caption = ''});
  final RadioSource source;
  final String id, caption;
  String get token => '${source.name}/$id';

  static RadioFact? parse(dynamic token) {
    if (token is! String) return null;
    final parts = token.split('/');
    if (parts.length < 2) return null;
    final source = RadioSource.values.where((s) => s.name == parts.first).firstOrNull;
    if (source == null) return null;
    if (source == RadioSource.lesson) {
      if (parts.length != 4 ||
          !StudyLanguage.values.any((e) => e.name == parts[1]) ||
          !SkillLevel.values.any((e) => e.name == parts[2]) ||
          !RegExp(r'^(0|[1-9][0-9]?)$').hasMatch(parts[3]) ||
          int.parse(parts[3]) >= lessonCount) {
        return null;
      }
    } else {
      if (!RegExp(r'^[1-9][0-9]{0,18}$').hasMatch(parts[1])) return null;
      if (parts.length != 2 &&
          !(parts.length == 3 &&
              source == RadioSource.task &&
              RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(parts[2]))) {
        return null;
      }
    }
    return RadioFact(source, parts.skip(1).join('/'));
  }
}

/// Called only after opting in. Never fetches unvisited days from a server.
class RadioArchive {
  final List<RadioFact> facts = [];
  bool pending = false;
  final Map<String, String> _local = {};
  final int? owner;
  String? reveal(RadioFact fact) => owner == LocalStore.activeOwner ? _local[fact.token] : null;

  RadioArchive(this.owner, {DateTime? today}) {
    if (owner == null || owner != LocalStore.activeOwner || !LocalStore.ready) return;
    List<Map<String, dynamic>> read(String key) => LocalStore.readList('cache::$key::u$owner') ?? const [];
    void add(RadioFact fact, String text) {
      if (_local.containsKey(fact.token)) return;
      _local[fact.token] = text;
      facts.add(fact);
    }

    final now = today ?? DateTime.now();
    final seen = <int>{};
    for (int i = 0; i < 30; i++) {
      final day = DateTime(now.year, now.month, now.day - i);
      final date = ymd(day);
      for (final row in read('tasks::$date')) {
        final t = TaskItem.fromJson(row);
        if (!t.isRecurring && !seen.add(t.id)) continue;
        if (!t.isDone || t.isCancelled || t.title.trim().isEmpty) continue;
        if (t.id <= 0) {
          pending = true;
          continue;
        }
        final key = t.isRecurring ? '${t.id}/$date' : t.id.toString();
        add(RadioFact(RadioSource.task, key, caption: '${day.day}.${date.substring(5, 7)}'), t.title);
      }
    }
    final academy = LocalStore.readMap('academy::u$owner');
    for (final lang in StudyLanguage.values) {
      final course = academy?[lang.name];
      if (course is! Map) continue;
      for (final level in SkillLevel.values) {
        final track = course[level.name];
        if (track is! Map || track['scores'] is! Map) continue;
        final scores = track['scores'] as Map;
        for (int i = 0; i < lessonCount; i++) {
          final score = scores['$i'];
          if (score is! int || score < 0 || score > 100) continue;
          final caption = '${lang.name.toUpperCase()} · ${level.code}';
          add(
            RadioFact(RadioSource.lesson, '${lang.name}/${level.name}/$i', caption: caption),
            '$caption · Урок ${i + 1} · $score%',
          );
        }
      }
    }
    for (final row in read('notebook::lists')) {
      final list = Checklist.fromJson(row);
      final items = read('notebook::items::${list.id}').map(ChecklistItem.fromJson);
      if (items.isEmpty || items.any((i) => !i.done || i.title.trim().isEmpty || i.listId != list.id)) {
        continue;
      }
      if (list.id <= 0 || items.any((i) => i.id <= 0)) {
        pending = true;
        continue;
      }
      add(RadioFact(RadioSource.list, '${list.id}'), list.name);
    }
    for (final row in read('notebook::notes')) {
      final note = Note.fromJson(row);
      if (note.isEmpty) continue;
      if (note.id <= 0) {
        pending = true;
        continue;
      }
      add(
        RadioFact(RadioSource.note, '${note.id}'),
        [note.title, note.body].where((s) => s.isNotEmpty).join('\n'),
      );
    }
  }
}

enum RadioPath {
  trust('Доверие'),
  range('Дальность');

  const RadioPath(this.label);
  final String label;
}

typedef RadioTurn = ({RadioFact fact, RadioPath path});

class RadioStation {
  const RadioStation({this.turns = const [], this.connected, this.aligned = false});
  final List<RadioTurn> turns;
  final RadioFact? connected;
  final bool aligned;
  int get count => turns.length;
  int get trust => turns.where((e) => e.path == RadioPath.trust).length;
  int get range => count - trust;
  bool get finished => count == 3;
  bool get needsAlignment => count == 1 && connected != null && !aligned;
  String get ending => trust == 3
      ? 'Наушники'
      : range == 3
      ? 'Общий двор'
      : 'Две дорожки';
  String get prize => trust == 3
      ? 'Значок кита'
      : range == 3
      ? 'Катушка городской волны'
      : 'Двойной переключатель';
  bool available(RadioFact fact) =>
      !finished &&
      !turns.any(
        (t) =>
            t.fact.token == fact.token ||
            (fact.source == RadioSource.note && t.fact.source == RadioSource.note),
      );
  RadioStation connect(RadioFact fact) =>
      connected == null && available(fact) ? RadioStation(turns: turns, connected: fact) : this;
  RadioStation disconnect() => RadioStation(turns: turns);
  RadioStation align(int word, int tick) =>
      needsAlignment && word == tick ? RadioStation(turns: turns, connected: connected, aligned: true) : this;
  RadioStation answer(RadioPath path) {
    final fact = connected;
    if (fact == null || needsAlignment || !available(fact)) return this;
    return RadioStation(turns: [...turns, (fact: fact, path: path)]);
  }

  Map<String, dynamic> save() => {
    'status': finished ? 'Эфир восстановлен' : 'Эфир $count из 3',
    'turns': [
      for (final turn in turns) {'source': turn.fact.token, 'path': turn.path.name},
    ],
    'connected': ?connected?.token,
    if (aligned) 'aligned': true,
  };

  factory RadioStation.load(Map<String, dynamic> map) {
    var station = const RadioStation();
    final turns = map['turns'];
    if (turns is! List) return station;
    for (final row in turns.take(3)) {
      if (row is! Map) return station;
      final fact = RadioFact.parse(row['source']);
      final path = RadioPath.values.where((p) => p.name == row['path']).firstOrNull;
      if (fact == null || path == null || !station.available(fact)) return station;
      station = station.connect(fact).align(0, 0).answer(path);
    }
    final connected = RadioFact.parse(map['connected']);
    if (connected != null) station = station.connect(connected);
    if (map['aligned'] == true) station = station.align(0, 0);
    return station;
  }
}
