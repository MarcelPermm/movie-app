import 'dart:math';

const identityPacks = {
  'Животные': [
    'Ленивец',
    'Пингвин',
    'Кенгуру',
    'Лиса',
    'Панда',
    'Белый медведь',
    'Кит',
    'Дельфин',
    'Слон',
    'Ворона',
    'Сова',
    'Морской конёк',
    'Хамелеон',
    'Летучая мышь',
    'Белка',
    'Капибара',
    'Ёж',
    'Дятел',
    'Бобр',
    'Лягушка',
    'Страус',
    'Осьминог',
    'Краб',
    'Жираф',
  ],
  'Профессии': [
    'Бариста',
    'Ветеринар',
    'Парикмахер',
    'Пилот',
    'Археолог',
    'Стюард',
    'Кондитер',
    'Стоматолог',
    'Метеоролог',
    'Космонавт',
    'Курьер',
    'Гид',
    'Фотограф',
    'Спасатель',
    'Режиссёр',
    'Скрипач',
    'Водитель автобуса',
    'Библиотекарь',
    'Флорист',
    'Журналист',
    'Каскадёр',
    'Иллюзионист',
    'Пожарный',
    'Детектив',
  ],
  'Вещи': [
    'Штопор',
    'Скейтборд',
    'Ключ',
    'Рюкзак',
    'Метроном',
    'Компас',
    'Караоке-микрофон',
    'Зубная щётка',
    'Кофемолка',
    'Бинокль',
    'Банкомат',
    'Чемодан',
    'Песочные часы',
    'Термос',
    'Телескоп',
    'Дрон',
    'Палатка',
    'Самокат',
    'Будильник',
    'Гамак',
    'Наушники',
    'Лейка',
    'Барабан',
    'Светофор',
  ],
  'Сложные': [
    'Эхо',
    'Понедельник',
    'Закат',
    'Северное сияние',
    'Вдохновение',
    'Отпуск',
    'Тишина',
    'Дежавю',
    'Бессонница',
    'Зевота',
    'Мираж',
    'Солнечное затмение',
    'Радуга',
    'Полнолуние',
    'Ожидание',
    'Пробка на дороге',
    'Сила тяжести',
    'Тень',
    'Сквозняк',
    'Удача',
    'Сюрприз',
    'Сон',
    'Отражение',
    'Гроза',
  ],
};

/// Один круг даёт каждому по одному ходу. Собственные ответы хранятся
/// только до окончания хода и не попадают в историю результатов.
class IdentityRound {
  final int count;
  final Random _random;
  final List<String> words;
  final List<String> _bag = [];
  final List<bool> results = [];
  int get guesser => results.length;
  int get host => (guesser + 1) % count;
  bool get complete => results.length == count;
  String? answer;

  IdentityRound(this.count, String pack, {Random? random})
    : assert(count >= 2 && count <= 12),
      words = identityPacks[pack] ?? identityPacks.values.expand((p) => p).toList(),
      _random = random ?? Random();

  void draw() {
    if (complete) return;
    if (_bag.isEmpty) {
      _bag.addAll(words);
      _bag.shuffle(_random);
      if (_bag.last == answer) _bag.insert(0, _bag.removeLast());
    }
    answer = _bag.removeLast();
  }

  void finish(bool success) {
    if (answer == null || complete) return;
    results.add(success);
    answer = null;
  }
}

const spyPlaces = {
  'В городе': [
    'Оперный театр',
    'Стадион',
    'Аквапарк',
    'Автосервис',
    'Аптека',
    'Цветочный магазин',
    'Салон красоты',
    'Пекарня',
    'Библиотека',
    'Планетарий',
    'Банк',
    'Музей',
  ],
  'В дороге': [
    'Аэропорт',
    'Вокзал',
    'Пляж',
    'Горнолыжный курорт',
    'Палаточный лагерь',
    'Круизный лайнер',
    'Поезд',
    'Заправка',
    'Отель',
    'Метро',
    'Маяк',
    'Парк аттракционов',
  ],
  'За гранью': [
    'Лунная база',
    'Пиратский корабль',
    'Замок с привидениями',
    'Лаборатория алхимика',
    'Подводный город',
    'Портал времени',
    'Храм в джунглях',
    'Бункер',
    'Остров динозавров',
    'Тронный зал',
    'Поверхность Марса',
    'Вулкан',
  ],
};
const spyQuestions = [
  'Какой звук вы слышите чаще всего?',
  'Какую вещь вы бы оставили дома?',
  'Что здесь может испортить настроение?',
  'Здесь обычно платят или получают деньги?',
  'Как вы одеты сегодня?',
  'Кто первым заметит ваше опоздание?',
  'Что меняется здесь ночью?',
  'Что вы принесли с собой?',
  'Зачем вам может понадобиться помощь?',
  'Чем здесь пахнет?',
  'Как узнать того, кто здесь впервые?',
  'Кому бы вы посоветовали это место?',
];
const spyMoods = [
  'Вы здесь впервые',
  'У вас сегодня выходной',
  'Вы здесь работаете',
  'Вы заблудились',
  'Вы ищете друга',
  'Вы очень спешите',
  'Вы приехали издалека',
  'Вы делаете фотографии',
  'Вы ищете выход',
  'Вы потеряли ключи',
  'Вы ждёте звонка',
  'Вам нужно побыть одному',
];

enum SpyOutcome { tied, wrongSuspect, lastChance, guessed, caught }

class SpyRound {
  final int count, spy;
  final String place;
  final List<String> places;
  final List<String> moods;
  final List<String> questions;
  final List<int> _votes;
  int _cast = 0;
  int get voter => _cast;
  bool get voteDone => _cast == count;
  String? _guess;

  SpyRound._(this.count, this.spy, this.places, this.place, this.moods, this.questions)
    : _votes = List.filled(count, 0);
  factory SpyRound(int count, String pack, {Random? random, String? previous}) {
    assert(count >= 3 && count <= 12);
    final rng = random ?? Random();
    final places = spyPlaces[pack]!;
    final pool = places.where((s) => s != previous).toList();
    return SpyRound._(
      count,
      rng.nextInt(count),
      places,
      pool[rng.nextInt(pool.length)],
      [...spyMoods]..shuffle(rng),
      [...spyQuestions]..shuffle(rng),
    );
  }

  /// Не публикуем промежуточный счёт и не храним, кто за кого голосовал.
  List<int> get totals => voteDone ? List.unmodifiable(_votes) : const [];
  bool cast(int suspect) {
    if (voteDone || suspect < 0 || suspect >= count || suspect == _cast) return false;
    _votes[suspect]++;
    _cast++;
    return true;
  }

  SpyOutcome? get outcome {
    if (!voteDone) return null;
    final maxVotes = _votes.reduce(max);
    if (_votes.where((n) => n == maxVotes).length > 1) return SpyOutcome.tied;
    if (_votes[spy] != maxVotes) return SpyOutcome.wrongSuspect;
    if (_guess == null) return SpyOutcome.lastChance;
    return _guess == place ? SpyOutcome.guessed : SpyOutcome.caught;
  }

  void guess(String choice) {
    if (outcome == SpyOutcome.lastChance && places.contains(choice)) _guess = choice;
  }
}
