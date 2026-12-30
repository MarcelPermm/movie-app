import 'dart:math';

enum Verdict {
  matched('Совпало'),
  roleOnly('Совпала только роль'),
  split('Разошлись'),
  conflict('Противоречит улике');

  const Verdict(this.label);
  final String label;
  bool get awarded => this == matched || this == roleOnly;
}

class AlibiRound {
  AlibiRound({
    this.garden = false,
    this.cherry = false,
    this.reversed = false,
    this.round = 0,
    this.surprise,
    Random? random,
  }) {
    final rng = random ?? Random();
    order = List.generate(
      2,
      (_) => [
        for (final n in [4, 2, 2, 4, 4, 4])
          List.generate(n, (i) => i)..shuffle(rng),
      ],
    );
  }

  final bool garden, cherry, reversed;
  final int round;
  final int? surprise;
  bool get window => round % 3 == 2;
  bool get sleeping => round % 3 == 1 && surprise == null;
  late final List<List<List<int>>> order;
  final answers = <List<int>>[[], []];
  final bets = <int>[];
  static const roles = ['А', 'Б'];
  static const routes = ['Портовая линия', 'Садовая линия'];
  static const cakes = ['Лимонный торт', 'Вишнёвый торт'];
  static const stops = ['Рыбный рынок', 'Оранжерея', 'Депо', 'Мост'];
  static const clues = [
    'След лапы',
    'Пятно на зонте',
    'Дырка от свечи',
    'Отпечаток фуражки',
  ];
  static const people = [
    'Фокусник с чемоданом',
    'Скрипачка',
    'Школьник в наушниках',
    'Женщина с кактусом',
  ];
  static const sleepy = [
    'Дирижёр с пюпитром',
    'Художница с рамой',
    'Подросток в костюме чайки',
    'Продавец шаров',
  ];
  static const surpriseClues = [
    'Из чемодана пропал белый кролик.',
    'На полу струна и канифоль.',
    'Весь вагон слышал музыку из наушников.',
    'Осталась земля и три колючки.',
  ];
  List<String> get topics => [
    'Посадка',
    window ? 'Окно' : 'Коробка',
    'Расположение',
    'Пассажир',
    'След',
    'Извинение',
  ];
  List<String> get passengers => sleeping ? sleepy : people;
  String get stop => stops[garden ? 1 : 0];
  String get receipt => cherry
      ? 'Шоколадная табличка, белая коробка, лента.'
      : 'Сахарные буквы, жёлтая коробка, бечёвка.';
  String get incident => garden
      ? 'В открытое окно ворвалась ветка сирени. Все пригнулись.'
      : 'Трамвай дёрнулся на мосту. Коробка скользнула по сиденью.';
  String get trace => cherry
      ? 'На ручке мокрого зонта блестит шоколадная глазурь.'
      : 'На крышке видны четыре подушечки и один большой след лапы.';

  String question(int witness, int q) {
    final a = witness == 0;
    return switch (q) {
      0 =>
        a
            ? 'Где вы сели?'
            : 'Какая остановка осталась за спиной после посадки?',
      1 when window =>
        a ? 'Кто открыл окно?' : 'Кто попросил напарника открыть окно?',
      1 =>
        a
            ? 'Кто первым подхватил коробку?'
            : 'Кто не успел подхватить коробку первым?',
      2 => 'С какой стороны от тебя стояла коробка до происшествия?',
      3 when sleeping =>
        a ? 'Кого разбудили на конечной?' : 'Кто проспал свою остановку?',
      3 =>
        a
            ? 'Кто попросил не загораживать проход?'
            : 'Кому вы освободили проход?',
      4 =>
        a ? 'Какой след вы показали Марте?' : 'Что сфотографировал кондуктор?',
      _ =>
        a
            ? 'Кто дописал «Извини»?'
            : 'Кто держал пакетик глазури, когда появилось «Извини»?',
    };
  }

  bool facesCabin(int witness) => (witness == 0) != reversed;
  String orientation(int witness) => facesCabin(witness)
      ? 'Впереди кабина. Двери справа, окна слева.'
      : 'Впереди заднее стекло. Двери слева, окна справа.';

  String option(int witness, int q, int value) => switch (q) {
    0 => stops[value],
    1 => ['Я', 'Напарник'][value],
    2 => ['Слева', 'Справа'][value],
    3 => passengers[value],
    4 => clues[value],
    _ =>
      value == 3
          ? 'Пассажир · ${passengers[answers[witness][3]]}'
          : ['А', 'Б', 'Кондуктор'][value],
  };

  // Witness B describes the other action (missing the box / asking to open
  // the window). B's "I" therefore points to the same actor as A's "I".
  int meaning(int witness, int q, int value) =>
      q == 2 && !facesCabin(witness) ? 1 - value : value;

  String translate(int witness, int q, int value) {
    if (q == 2) return meaning(witness, q, value) == 0 ? 'У окон' : 'У дверей';
    final actor = roles[meaning(witness, q, value)];
    if (window) return 'Окно открыл свидетель $actor.';
    return 'Первым подхватил коробку свидетель $actor.';
  }

  int? requiredValue(int q) => switch (q) {
    0 => garden ? 1 : 0,
    3 => surprise,
    4 => cherry ? 1 : 0,
    _ => null,
  };

  Verdict verdict(int q) {
    final a = meaning(0, q, answers[0][q]);
    final b = meaning(1, q, answers[1][q]);
    final required = requiredValue(q);
    if (required != null && (a != required || b != required)) {
      return Verdict.conflict;
    }
    // The passenger's identity is already scored in question four.
    if (q == 5 && a == 3 && b == 3 && answers[0][3] != answers[1][3]) {
      return Verdict.roleOnly;
    }
    return a == b ? Verdict.matched : Verdict.split;
  }

  int get score => List.generate(6, verdict).where((v) => v.awarded).length;
  bool predicted(int q) => !verdict(q).awarded;
  int get hits => bets.where(predicted).length;
  String get ending => score == 6
      ? 'Вам можно доверить свечи'
      : score >= 4
      ? 'Свидетели с кремом на рукавах'
      : 'Два разных трамвая';
  String version(int witness) {
    final a = answers[witness];
    String value(int q) => option(witness, q, a[q]);
    return 'Посадка · ${value(0)}\n${translate(witness, 1, a[1])}\n'
        'Коробка · ${translate(witness, 2, a[2]).toLowerCase()}\nПассажир · ${value(3)}\n'
        'Улика · ${value(4)}\nСлово «Извини» · ${value(5)}';
  }
}
