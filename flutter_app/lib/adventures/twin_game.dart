enum Plan {
  lesson('Урок'),
  movie('Кино'),
  game('Игра'),
  book('Книга'),
  other('Другое');

  const Plan(this.title);
  final String title;
}

String _date(DateTime when) => '${when.year}-${when.month}-${when.day}';
String twinTime(DateTime when) =>
    '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';

List<Plan> _plans(Object? value, int limit) {
  if (value is! List) return [];
  return value.map((item) => Plan.values.asNameMap()[item]).whereType<Plan>().take(limit).toList();
}

/// Entries are newest first. A tie stays with the first (most recent) choice.
class Guess {
  const Guess._(this.twin, this.repeat, this.frequency, this.count, this.tie, this.fromMemory);

  factory Guess(List<Plan> examples, int fromMemory) {
    final counts = <Plan, int>{};
    int frequency = 0;
    Plan twin = Plan.game;
    for (final example in examples) {
      counts[example] = (counts[example] ?? 0) + 1;
    }
    for (final entry in counts.entries) {
      if (entry.value > frequency) {
        frequency = entry.value;
        twin = entry.key;
      }
    }
    final tie = counts.values.where((count) => count == frequency).length > 1;
    return Guess._(twin, examples.firstOrNull, frequency, examples.length, tie, fromMemory);
  }
  final Plan twin;
  final Plan? repeat;
  final int frequency, count, fromMemory;
  final bool tie;

  String get reason {
    if (count == 0) {
      return 'Я пока тебя не знаю. Для первой пробы выбираю короткую игру. Повтору пока нечего повторять.';
    }
    final source = fromMemory > 0 ? ' Из них по памяти — $fromMemory.' : '';
    final why = tie ? ' При равенстве выбираю самое недавнее из частых занятий.' : '';
    final sample = count < 3 || tie ? ' Пока мало примеров.' : '';
    return 'Самый частый выбор — «${twin.title}» ($frequency из $count).$source$why Простой повтор берёт последний выбор — «${repeat!.title}».$sample';
  }
}

class TwinRound {
  TwinRound(this.start, this.guess, {required this.eligible, this.open = false, this.actual});
  final DateTime start;
  final Guess guess;
  final bool eligible;
  bool open;
  Plan? actual;
  DateTime get deadline => start.add(const Duration(minutes: 15));
  bool get duel => actual != null && !open && eligible;
  bool get differ => guess.repeat != null && guess.twin != guess.repeat;
  bool get twinPoint => duel && differ && actual == guess.twin;
  bool get repeatPoint => duel && differ && actual == guess.repeat;
  String get result {
    if (guess.repeat == null) {
      return actual == guess.twin ? 'Угадал с первой попытки!' : 'Первая догадка не сбылась.';
    }
    if (!differ) {
      return actual == guess.twin ? 'Оба угадали. Счёт прежний.' : 'Оба промахнулись. Счёт прежний.';
    }
    if (actual == guess.twin) return twinPoint ? 'Очко двойнику!' : 'Двойник угадал.';
    if (actual == guess.repeat) return repeatPoint ? 'Очко простому повтору!' : 'Простой повтор угадал.';
    return 'Ты удивил обоих.';
  }

  Map<String, dynamic> snapshot() => {
    'start': start.millisecondsSinceEpoch,
    'eligible': eligible,
    'open': open,
    'twin': guess.twin.name,
    if (guess.repeat != null) 'repeat': guess.repeat!.name,
    'count': guess.count,
    'frequency': guess.frequency,
    'tie': guess.tie,
    'memories': guess.fromMemory,
    if (actual != null) 'actual': actual!.name,
  };

  static TwinRound? read(Object? value) {
    if (value is! Map) return null;
    final ms = value['start'];
    if (ms is! int || ms < 0 || ms > 253402214400000) return null;
    final when = DateTime.fromMillisecondsSinceEpoch(ms);
    final twin = Plan.values.asNameMap()[value['twin']];
    final repeat = Plan.values.asNameMap()[value['repeat']];
    final count = value['count'];
    final frequency = value['frequency'];
    if (twin == null ||
        count is! int ||
        count < 0 ||
        count > 7 ||
        frequency is! int ||
        frequency < 0 ||
        frequency > count ||
        (repeat == null) != (count == 0)) {
      return null;
    }
    final memories = value['memories'];
    final n = memories is int && memories >= 0 && memories <= count ? memories : 0;
    return TwinRound(
      when,
      Guess._(twin, repeat, frequency, count, value['tie'] == true, n),
      eligible: value['eligible'] == true && count - n >= 3,
      open: value['open'] == true,
      actual: Plan.values.asNameMap()[value['actual']],
    );
  }
}

class TwinGame {
  List<Plan> memories = [];
  List<TwinRound> history = [];
  TwinRound? active;
  DateTime? _lastCheck;
  String? _lastDuelDay;
  bool expired = false;

  List<Plan> get observations => history.where((r) => !r.open).map((r) => r.actual!).take(7).toList();
  List<TwinRound> get duels => history.where((r) => r.duel).take(7).toList();
  int get twinScore => duels.where((r) => r.twinPoint).length;
  int get repeatScore => duels.where((r) => r.repeatPoint).length;
  int get differences => duels.where((r) => r.differ).length;

  Guess nextGuess() {
    final recent = observations;
    final seed = recent.length < 3 ? memories : const <Plan>[];
    return Guess([...recent, ...seed], seed.length);
  }

  bool canDuel(DateTime now) => observations.length >= 3 && _date(now) != _lastDuelDay;
  void begin(DateTime now, {bool demo = false}) {
    if (active != null) return;
    expired = false;
    _lastCheck = now;
    active = TwinRound(now, demo ? Guess([], 0) : nextGuess(), eligible: !demo && canDuel(now), open: demo);
  }

  bool checkTime(DateTime now) {
    final round = active;
    if (round == null) return false;
    if (now.isBefore(_lastCheck ?? round.start) ||
        now.isBefore(round.start) ||
        !now.isBefore(round.deadline)) {
      active = null;
      expired = true;
      return true;
    }
    _lastCheck = now;
    return false;
  }

  void reveal(DateTime now) {
    if (!checkTime(now)) active?.open = true;
  }

  void finish(Plan? action, DateTime now) {
    if (checkTime(now)) return;
    final round = active;
    if (round == null) return;
    active = null;
    if (action == null) return;
    round.actual = action;
    history = [round, ...history.take(13)];
    if (round.duel) _lastDuelDay = _date(round.start);
  }

  void undo() {
    if (active != null || history.isEmpty) return;
    final removed = history.removeAt(0);
    if (removed.duel) _lastDuelDay = duels.isEmpty ? null : _date(duels.first.start);
  }

  Map<String, dynamic> snapshot() => {
    'status': active != null ? 'Прогноз готов' : 'Попыток в журнале · ${history.length}',
    'memory': true,
    'seed': [for (final item in memories) item.name],
    'history': [for (final trial in history) trial.snapshot()],
    if (_lastDuelDay != null) 'lastDuel': _lastDuelDay,
    if (active != null) ...{'active': active!.snapshot(), 'checked': _lastCheck?.millisecondsSinceEpoch},
  };

  static TwinGame restore(Map<String, dynamic> doc, DateTime now) {
    final game = TwinGame();
    if (doc['memory'] != true) return game;
    game.memories = _plans(doc['seed'], 3);
    final history = doc['history'];
    if (history is List) {
      game.history = history
          .map(TwinRound.read)
          .whereType<TwinRound>()
          .where((r) => r.actual != null)
          .take(14)
          .toList();
    }
    final lastDuel = doc['lastDuel'];
    if (lastDuel is String && RegExp(r'^\d{4}-\d{1,2}-\d{1,2}$').hasMatch(lastDuel)) {
      game._lastDuelDay = lastDuel;
    }
    final round = TwinRound.read(doc['active']);
    if (round != null && round.actual == null) {
      game.active = round;
      final checked = doc['checked'];
      if (checked is int &&
          checked >= round.start.millisecondsSinceEpoch &&
          checked < round.deadline.millisecondsSinceEpoch) {
        game._lastCheck = DateTime.fromMillisecondsSinceEpoch(checked);
      }
      game.checkTime(now);
    }
    return game;
  }
}
