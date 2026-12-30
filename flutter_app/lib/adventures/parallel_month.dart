import 'dart:math';

enum Town {
  home('Дома', 'Найти мастера из старого двора'),
  valencia('Валенсия', 'Найти второй стул в альбоме Лусии');

  const Town(this.label, this.promise);
  final String label, promise;
  Town get other => this == home ? valencia : home;
}

enum Errand {
  shoot(
    'Взять заказ на съёмку',
    300,
    'Зал освободят в 23:50. Общий снимок пройдёт без тебя.',
    'Афиша с твоим именем',
  ),
  film(
    'Оцифровать старую плёнку',
    -120,
    'Разглядишь имя второй семьи и успеешь к 23:40.',
    'Негатив с именем семьи',
  ),
  walk(
    'Пройти по адресам',
    0,
    'Свидетель разрешает показать только стул. К 23:40 ты свободен.',
    'Голос свидетеля',
  );

  const Errand(this.label, this.delta, this.preview, this.keepsake);
  final String label, preview, keepsake;
  final int delta;
}

enum PlotTwist {
  flood('Течь в мастерской', -240, 'Половину отпечатков залило. Сушим на верёвке.', 'След воды'),
  prize('Премия зрителей', 160, 'Кто-то голосовал за нас ещё весной!', 'Наклейка с солнцем'),
  keys('Вторая связка ключей', 0, 'Проверни дважды. Дверь тугая.', 'Ключ от дальней комнаты');

  const PlotTwist(this.label, this.delta, this.note, this.mark);
  final String label, note, mark;
  final int delta;
}

enum Postcard {
  portrait('Двойной портрет', 160),
  invite('Место за тобой', 0),
  exchange('Теперь твоя очередь', 0);

  const Postcard(this.label, this.cost);
  final String label;
  final int cost;
}

typedef CityCosts = ({int income, int rent, int daily, int move});

/// The calculator is held by the screen only. No serialization on this type.
class MonthBudget {
  const MonthBudget({
    this.reserve = 450,
    this.home = (income: 1800, rent: 850, daily: 440, move: 0),
    this.valencia = (income: 1800, rent: 1000, daily: 500, move: 300),
  });

  final int reserve;
  final CityCosts home, valencia;
  CityCosts forTown(Town town) => town == Town.home ? home : valencia;

  static int? parse(String input) {
    final raw = input.trim().replaceAll(RegExp(r'[ \u00A0\u202F]'), '');
    return RegExp(r'^[0-9]{1,8}$').hasMatch(raw) ? int.parse(raw) : null;
  }

  List<(String, int)> ledger(Town town) {
    final costs = forTown(town);
    return [
      ('Запас', reserve),
      ('Доход', costs.income),
      ('Жильё', -costs.rent),
      ('Еда и дорога', -costs.daily),
      ('Переезд', -costs.move),
    ];
  }

  int start(Town town) => ledger(town).fold(0, (sum, row) => sum + row.$2);
}

// No free-form text or numbers from the calculator enter a saved branch.
class Life {
  const Life({this.town, this.errand, this.opened = false, this.card});
  final Town? town;
  final Errand? errand;
  final bool opened;
  final Postcard? card;

  int get day => town == null
      ? 1
      : errand == null
      ? 10
      : !opened
      ? 16
      : card == null
      ? 27
      : 30;
  bool get late => errand == Errand.shoot;

  List<(String, int)> ledger(MonthBudget budget, PlotTwist twist) => [
    ...budget.ledger(town!),
    if (errand != null) ('10 · ${errand!.label}', errand!.delta),
    if (opened) ('16 · ${twist.label}', twist.delta),
    if (card != null) ('27 · ${card!.label}', -card!.cost),
  ];

  int balance(MonthBudget budget, PlotTwist twist) =>
      ledger(budget, twist).fold(0, (sum, row) => sum + row.$2);

  Map<String, dynamic> _encode() => {
    'town': ?town?.name,
    'errand': ?errand?.name,
    'opened': opened,
    'card': ?card?.name,
  };

  static Life _decode(dynamic data) {
    if (data is! Map) return const Life();
    final town = Town.values.where((v) => v.name == data['town']).firstOrNull;
    if (town == null) return const Life();
    final errand = Errand.values.where((v) => v.name == data['errand']).firstOrNull;
    final opened = errand != null && data['opened'] == true;
    return Life(
      town: town,
      errand: errand,
      opened: opened,
      card: opened ? Postcard.values.where((v) => v.name == data['card']).firstOrNull : null,
    );
  }
}

/// A rewind keeps the original negative and plays back all other choices.
/// If a copied expense no longer fits, the player decides how to replace it.
class StoryMonth {
  const StoryMonth(this.twist, {this.life = const Life(), this.original, this.replay});

  factory StoryMonth.fresh({PlotTwist? excluding}) {
    final deck = PlotTwist.values.where((e) => e != excluding).toList();
    return StoryMonth(deck[Random().nextInt(deck.length)]);
  }

  final PlotTwist twist;
  final Life life;
  final Life? original, replay;

  StoryMonth rewind(int day) {
    if (life.day != 30 || ![1, 10, 27].contains(day)) return this;
    return StoryMonth(
      twist,
      original: original ?? life,
      replay: life,
      life: Life(town: day > 1 ? life.town : null, errand: day > 10 ? life.errand : null, opened: day == 27),
    );
  }

  StoryMonth _advance(Life next) =>
      StoryMonth(twist, original: original, life: next, replay: next.day == 30 ? null : replay);

  StoryMonth chooseTown(Town town, MonthBudget budget) {
    if (life.day != 1) return this;
    final next = _advance(Life(town: town));
    return replay == null ? next : next.chooseErrand(replay!.errand!, budget);
  }

  StoryMonth chooseErrand(Errand errand, MonthBudget budget) {
    if (life.day != 10 || (errand.delta < 0 && budget.start(life.town!) + errand.delta < 0)) {
      return this;
    }
    final next = _advance(Life(town: life.town, errand: errand));
    return replay == null ? next : next.open().send(replay!.card!, budget);
  }

  StoryMonth open() =>
      life.day == 16 ? _advance(Life(town: life.town, errand: life.errand, opened: true)) : this;

  StoryMonth send(Postcard card, MonthBudget budget) {
    if (life.day != 27 || (card.cost > 0 && life.balance(budget, twist) < card.cost)) {
      return this;
    }
    return _advance(Life(town: life.town, errand: life.errand, opened: true, card: card));
  }

  Map<String, dynamic> save() => {
    'status': life.day == 30 ? (original == null ? 'Месяц прожит' : 'Две жизни') : 'День ${life.day} из 30',
    'twist': twist.name,
    'life': life._encode(),
    'original': ?original?._encode(),
    'replay': ?replay?._encode(),
  };

  factory StoryMonth.load(Map<String, dynamic> data) {
    final event = PlotTwist.values.where((v) => v.name == data['twist']).firstOrNull;
    if (event == null) return StoryMonth.fresh();
    final origin = Life._decode(data['original']);
    final last = Life._decode(data['replay']);
    final life = Life._decode(data['life']);
    return StoryMonth(
      event,
      life: life,
      original: origin.day == 30 ? origin : null,
      replay: origin.day == 30 && last.day == 30 && life.day != 30 ? last : null,
    );
  }
}
