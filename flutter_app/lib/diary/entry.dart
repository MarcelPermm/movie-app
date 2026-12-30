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
  final levels = <int, int>{}, tags = <int>{};
  final reflection = [for (final p in _prompts) List.filled(p.length - 1, '')];
  List<String> get answers => path < 0 ? [] : reflection[path];
  bool get empty =>
      mood < 0 &&
      energy < 0 &&
      note.trim().isEmpty &&
      levels.isEmpty &&
      tags.isEmpty &&
      answers.every((s) => s.trim().isEmpty);
  bool get details => energy >= 0 || levels.isNotEmpty || tags.isNotEmpty || path >= 0;
  bool get hasDraft => !empty || id != null || reflection.expand((v) => v).any((s) => s.trim().isNotEmpty);
  _Entry(this.date, [this.id]);

  Map<String, dynamic> encode() => {
    'date': date.toIso8601String().substring(0, 10),
    'time': time.isEmpty ? _clock(DateTime.now()) : time,
    'txt': note.trim(),
    'm': mood,
    'energy': energy,
    'path': path,
    'tags': tags.toList()..sort(),
    'levels': {for (final e in levels.entries) e.key.toString(): e.value},
    'answers': answers.map((s) => s.trim()).toList(),
  };

  static _Entry? decode(String id, dynamic data) {
    if (data is! Map || data['date'] is! String || data['time'] is! String) return null;
    final date = DateTime.tryParse(data['date']);
    if (date == null ||
        date.year < 1900 ||
        date.toIso8601String().substring(0, 10) != data['date'] ||
        !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(data['time'])) {
      return null;
    }
    int index(dynamic n, List values) => n is int && n >= 0 && n < values.length ? n : -1;
    final row = _Entry(date, id)
      ..time = data['time']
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
    if (data['answers'] case List answers) {
      for (var i = 0; i < math.min(row.answers.length, answers.length); i++) {
        if (answers[i] is String) row.answers[i] = answers[i];
      }
    }
    return row.empty ? null : row;
  }
}
