part of 'diary_screen.dart';

const _moods = ['Тяжело', 'Так себе', 'Ровно', 'Хорошо', 'Отлично'];
const _feelings = [
  'Радость',
  'Тревога',
  'Спокойствие',
  'Злость',
  'Грусть',
  'Интерес',
  'Усталость',
  'Нежность',
  'Обида',
  'Вдохновение',
];
const _events = ['Работа', 'Сон', 'Прогулка', 'Друзья', 'Спорт', 'Дом', 'Поездка', 'Кино', 'Учёба', 'Отдых'];
const _energy = ['Мало', 'Хватает', 'Много'];
const _prompts = [
  [
    'Разобрать мысль',
    'Что произошло?',
    'Что я почувствовал?',
    'Какая мысль пришла в голову?',
    'Что говорит в её пользу?',
    'Что ей противоречит?',
    'Как ещё можно посмотреть на это?',
    'Что я чувствую теперь?',
  ],
  [
    'Поддержать себя',
    'Что сейчас особенно трудно?',
    'Что я сказал бы близкому другу в такой ситуации?',
    'Что из этого могу сделать для себя?',
  ],
  [
    'Оставить в памяти',
    'Какой момент я хочу запомнить?',
    'Что в нём было для меня важным?',
    'Как повторить что-то похожее?',
  ],
  // Entries use numeric paths and positional answers. Preserve the three V6
  // paths verbatim so an older answer always appears under its own question.
  [
    'Разобрать по шагам',
    'Что произошло?',
    'Какие чувства появились?',
    'Какая мысль возникла?',
    'Что ещё могло бы это объяснить?',
    'Что мне сейчас поможет?',
  ],
  ['Следующий шаг', 'Что мне сейчас поможет?'],
  ['Запомнить деталь', 'Какую деталь хочется запомнить?'],
  // Path IDs are shared with other devices. Append new prompts only.
  [
    'Мой день',
    'Какой момент сегодня запомнился?',
    'Что порадовало или огорчило?',
    'Что из этого дня хочется сохранить?',
  ],
  [
    'Приятный момент',
    'В какой момент стало хорошо?',
    'Какая деталь до сих пор перед глазами?',
    'Есть ли что-то, за что я благодарен?',
  ],
  [
    'Тревога',
    'Что сейчас тревожит?',
    'Что об этом уже известно наверняка?',
    'Что в моих силах сделать сейчас?',
  ],
  [
    'Усталость',
    'На что сегодня ушло больше всего сил?',
    'Что можно спокойно отложить?',
    'Какой отдых мне сейчас доступен?',
  ],
  [
    'Злость',
    'Что меня задело?',
    'Что мне важно защитить?',
    'Что хочется сказать, когда буду готов к разговору?',
  ],
  [
    'Неопределённость',
    'На какой вопрос пока нет ответа?',
    'Что остаётся опорой прямо сейчас?',
    'Когда имеет смысл вернуться к этому вопросу?',
  ],
  [
    'Одиночество',
    'Каких моментов с другими мне не хватает?',
    'Какой контакт сейчас был бы комфортным?',
    'Что я могу сделать для себя сегодня?',
  ],
  [
    'Сложный выбор',
    'Между какими вариантами я выбираю?',
    'Что для меня важнее всего в этом решении?',
    'Что я получаю и чем рискую в каждом варианте?',
    'Какой маленький шаг поможет мне определиться?',
  ],
];
const _week = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
const _months = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];
DateTime get _today => DateUtils.dateOnly(DateTime.now());
DateTime _shift(DateTime d, int n) => DateUtils.addDaysToDate(d, n);
String _pretty(DateTime d) => '${d.day} ${_months[d.month - 1]}${d.year == _today.year ? '' : ' ${d.year}'}';
String _two(int i) => i.toString().padLeft(2, '0');
String _clock(DateTime now) => '${_two(now.hour)}:${_two(now.minute)}';

class _Entry {
  final String? id;
  final DateTime date;
  String time = '', note = '';
  int mood = -1, active = 0, energy = -1, path = -1;
  int? marker;
  int step = 0;
  String? base;
  bool hidden = false, paused = false;
  final levels = <int, int>{}, tags = <int>{};
  // Most records contain only a mood or a note. Allocate only answered paths.
  final _sets = <int, List<String>>{};
  List<String> answersFor(int p) => _sets.putIfAbsent(p, () => List.filled(_prompts[p].length - 1, ''));
  List<String> get answers => path < 0 ? const [] : answersFor(path);
  Iterable<int> get answered => _sets.keys.where((p) => _sets[p]!.any((a) => a.trim().isNotEmpty));
  bool get empty =>
      mood < 0 && energy < 0 && note.trim().isEmpty && levels.isEmpty && tags.isEmpty && answered.isEmpty;
  bool get hasDraft => !empty || id != null;
  _Entry(this.date, [this.id]);

  Map<String, dynamic> encode({bool draft = false}) => {
    'date': date.toIso8601String().substring(0, 10),
    'time': time.isEmpty && !draft ? _clock(DateTime.now()) : time,
    'txt': draft ? note : note.trim(),
    'm': mood,
    'energy': energy,
    'path': path,
    'tags': tags.toList()..sort(),
    'levels': {for (final e in levels.entries) e.key.toString(): e.value},
    'answers': draft ? answers : answers.map((s) => s.trim()).toList(),
    if (hidden) 'hidden': true,
    if (answered.any((p) => p != path))
      'otherAnswers': {
        for (final p in answered)
          if (p != path) '$p': draft ? answersFor(p) : answersFor(p).map((s) => s.trim()).toList(),
      },
    if (draft) ...{'id': id, 'base': base, 'step': step, 'paused': paused, 'active': active},
  };

  static _Entry? decode(String? id, dynamic data, {bool draft = false}) {
    if (data is! Map || data['date'] is! String || data['time'] is! String) return null;
    final date = DateTime.tryParse(data['date']);
    if (date == null ||
        date.year < 1900 ||
        date.toIso8601String().substring(0, 10) != data['date'] ||
        (!(draft && data['time'] == '') && !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(data['time']))) {
      return null;
    }
    int index(dynamic n, List values) => n is int && n >= 0 && n < values.length ? n : -1;
    final row = _Entry(date, id)
      ..time = data['time']
      ..hidden = data['hidden'] == true
      ..note = data['txt'] is String ? data['txt'] : ''
      ..mood = index(data['m'], _moods)
      ..energy = index(data['energy'], _energy)
      ..path = index(data['path'], _prompts);
    if (data['levels'] case Map levels) {
      for (final MapEntry(:key, :value) in levels.entries) {
        final k = index(int.tryParse('$key'), _feelings);
        if (k >= 0 && value is int && value > 0 && value <= 10) row.levels[k] = value;
      }
    }
    if (row.levels.isNotEmpty) row.active = row.levels.keys.first;
    if (data['tags'] case List tags) {
      row.tags.addAll(tags.whereType<int>().where((i) => index(i, _events) >= 0));
    }
    void readAnswers(List<String> target, dynamic answers) {
      if (answers is! List) return;
      for (var i = 0; i < math.min(target.length, answers.length); i++) {
        if (answers[i] is String) target[i] = answers[i];
      }
    }

    readAnswers(row.answers, data['answers']);
    if (data['otherAnswers'] case Map other) {
      for (var p = 0; p < _prompts.length; p++) {
        if (p != row.path && other['$p'] is List) readAnswers(row.answersFor(p), other['$p']);
      }
    }
    if (draft) {
      row.base = data['base'] is String ? data['base'] : null;
      row.paused = data['paused'] == true;
      row.step = math.max(0, index(data['step'], row.answers));
      final active = index(data['active'], _feelings);
      if (active >= 0) row.active = active;
    }
    return row.empty && !(draft && row.hasDraft) ? null : row;
  }
}
