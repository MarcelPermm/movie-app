enum Evidence {
  take(
    'К1',
    'Кино',
    'Репетиции',
    '16 июня · 16:05',
    'Дубль Р-17 · 11 секунд. Микрофон в зале.\n\n'
        'Ника. «Я здесь. Девятый ряд, двенадцатое место. Свет пока не давайте».\n'
        '[Удар сиденья, скрип и два щелчка.]\n'
        'Мужской голос. «Стой! У меня пуговица в кадре». [Смех.]\n\n'
        'Ника на полях. «Папино кресло опять стучит дважды. Звук оставляем».',
  ),
  log(
    'К2',
    'Кино',
    'Журнал эфира',
    '19 июня · 19:18:04',
    'Выполнено. Ручной пуск с пульта П-2. Воспроизведён дубль Р-17 от 16 июня целиком. Микрофон зала выключен.\n\n'
        'Записи после сохранения не заменяются. Каждый новый дубль получает свой номер.',
  ),
  chair(
    'З1',
    'Задачи',
    'Доставка кресла',
    '17 июня · 14:40',
    'Завершено. Отвезти кресло 9–12 в малый зал Дома речников.\n\n'
        'Акт приёмки. «Получил деревянное кресло. Скрипит дважды, как и просили. Пётр».',
  ),
  shift(
    'З2',
    'Задачи',
    'Дежурство',
    '19 июня · 18:50',
    'Дежурят Вера, звукорежиссёр Глеб и билетёр Лёша. Пульт П-2 в закрытой аппаратной. '
        'Сегодня открыть дверь и запустить эфир могут только Вера и Глеб. Для пуска нужна ладонь у самого пульта.\n\n'
        'Дистанционный пуск и таймер выключены. Проверка пройдена.',
  ),
  square(
    'З3',
    'Задачи',
    'Выездной эфир',
    '19 июня · 19:16–19:21',
    'Городской сквер, в 900 метрах от аппаратной. '
        'Организаторы прислали непрерывную запись открытого урока с двух камер. '
        'В 19:18:04 Глеб держит микрофон на сцене.',
  ),
  tickets(
    'Б1',
    'Бюджет',
    'Два билета',
    '18 июня',
    'Дом речников · Малый зал\n19 июня · 19:35 · Места 1 и 2\nЛьготный и сопровождающий. Получатель Н. Белова.\n\n'
        'Билеты куплены. Вход ещё не подтверждён.',
  ),
  refund(
    'Б2',
    'Бюджет',
    'Такси до вокзала',
    '19 июня · 18:46',
    'Заказ отменён до подачи. Полный возврат.',
  ),
  letter(
    'Т1',
    'Тетрадь',
    'Черновик',
    '14 июня',
    '«Пап, ты сорок лет показывал людям кино. В последний раз я сяду рядом и буду шептать тебе, что на экране. '
        'Если захочешь, только нам двоим. Я помню, как ты просил, чтобы зал тебя не жалел».',
  ),
  copies(
    'Т2',
    'Тетрадь',
    'Копии фильма',
    '19 июня · 17:30',
    '«Большая копия проверена, начнётся в 20:00 без меня. Маленькая копия на 12 минут, без слов, для П. Б. '
        'Фильм „Пока горит фонарь“. У Веры текст вступления на случай, если я задержусь».',
  );

  const Evidence(this.id, this.folder, this.title, this.date, this.text);
  final String id, folder, title, date, text;
}

enum Deduction {
  source(
    'Что прозвучало в 19:18?',
    [
      'Живой микрофон «Орбиты»',
      'Архивный дубль от 16 июня',
      'Звонок из Дома речников',
    ],
    1,
    {Evidence.take, Evidence.log},
    'Скрип выдаёт кресло, но его могли перевезти. Найди сам дубль и подтверждение пуска.',
  ),
  operator(
    'Кто нажал пуск?',
    ['Глеб', 'Лёша', 'Ника', 'Вера'],
    3,
    {Evidence.log, Evidence.shift, Evidence.square},
    'Чей доступ действовал и кто физически мог дотянуться до пульта в эту секунду?',
  ),
  address(
    'Где стоит проверить Нику?',
    ['Малый зал Дома речников в 19:35', 'Вокзал', 'Большой зал «Орбиты»'],
    0,
    {Evidence.tickets, Evidence.chair},
    'Сверь адрес доставки и билеты. Покупка ещё не означает, что Ника вошла.',
  );

  const Deduction(
    this.question,
    this.options,
    this.answer,
    this.proof,
    this.hint,
  );
  final String question, hint;
  final List<String> options;
  final int answer;
  final Set<Evidence> proof;
}

enum Cut {
  public(
    'Назвать Веру в эфире',
    'Вера услышит обвинение вместе со всем залом.',
    'Чужой микрофон',
    '«В 19:18 прозвучала старая запись. Её включила Вера. Ника в безопасности. Начало в восемь».\n\n'
        'Вера снимает бейдж. «Я хотела выиграть двадцать минут. У меня были слова, но они все оказались её словами».\n\n'
        'Вступление читаешь ты. Оба показа состоялись. Ника пишет лично. «Спасибо, что папа остался за кадром. Жаль, что Вера узнала обо всём последней». В конце сообщения два щелчка.',
  ),
  private(
    'Дать Вере исправить эфир',
    'Вера сможет объясниться до первого кадра.',
    'Два зала',
    'Вера по телефону. «На мониторе триста лиц. Не смогла произнести первую строчку. А на пульте была её репетиция. Нажала, как дура».\n\n'
        'Ты. «Начни так. „Сейчас вы услышите мой голос“».\n\n'
        'Вера в эфире. «Сейчас вы услышите мой голос. Предыдущая запись была с репетиции. Я запустила её без разрешения. Простите. '
        'А теперь у нас для вас два свободных места. В десятом ряду. В девятом одно занято за сто лет вперёд».\n\n'
        'С разрешения Ники Вера передаёт из малого зала только два щелчка. Их слышат оба зала.',
  ),
  later(
    'Остаться с Никой на связи',
    'Зал узнает о подмене только после фильма.',
    'На один кадр позже',
    'Ника. «Побудь с нами. Мне всё время кажется, что я чуть-чуть опаздываю со словами».\n\n'
        'Ты. «Начни с его рук».\n\n'
        'В 20:12 приходит черновик исправления. Вера пишет. «Уже трое пишут, что видели её в зале. Один даже помахал ей».\n\n'
        'После титров ты исправляешь ошибку. Утром газета печатает маленькое опровержение.',
  );

  const Cut(this.choice, this.consequence, this.title, this.text);
  final String choice, consequence, title, text;
}

class CaseRow {
  CaseRow(this.rule);
  final Deduction rule;
  int? choice;
  final Set<Evidence> proof = {};
  int mistakes = 0;
  bool assisted = false;
  bool solved = false;
  bool get precise =>
      solved &&
      mistakes == 0 &&
      !assisted &&
      correct &&
      proof.length == rule.proof.length;
  bool get correct => choice == rule.answer && proof.containsAll(rule.proof);

  String? check() {
    if (solved) return null;
    if (correct) {
      solved = true;
      return null;
    }
    mistakes++;
    if (rule == Deduction.address &&
        (choice == 1 || proof.contains(Evidence.refund))) {
      return 'Заказ отменён до подачи. Что здесь подтверждает саму поездку?';
    }
    if (choice != rule.answer) return rule.hint;
    return switch (rule.proof.difference(proof).first) {
      Evidence.take => 'Найди исходную стенограмму с датой репетиции.',
      Evidence.log =>
        'Не хватает журнала пуска. Какой источник включили в эфир?',
      Evidence.shift => 'Докажи, кто имел доступ к пульту.',
      Evidence.square => 'Нужно исключить второго человека с доступом.',
      Evidence.tickets => 'Нужно подтвердить время показа.',
      Evidence.chair => 'Найди акт приёмки кресла.',
      _ => rule.hint,
    };
  }
}

class MysteryCase {
  MysteryCase();
  bool started = false;
  final rows = Deduction.values.map(CaseRow.new).toList();
  final Set<Evidence> seen = {};
  bool interviewed = false, requested = false, confirmed = false;
  int best = 0;
  final Set<Cut> endings = {};
  Cut? ending;
  int get solved => rows.where((r) => r.solved).length;
  CaseRow? get active => solved == rows.length ? null : rows[solved];
  int get score => rows.where((r) => r.precise).length;
  bool get canCallBack => requested && active == null;
  void answer() {
    if (!canCallBack) return;
    confirmed = true;
    seen.addAll([Evidence.letter, Evidence.copies]);
  }

  void finish(Cut outcome) {
    if (!confirmed) return;
    ending = outcome;
    endings.add(outcome);
    if (score > best) best = score;
  }

  MysteryCase restart() => MysteryCase()
    ..best = best
    ..endings.addAll(endings);

  Map<String, dynamic> toJson() => {
    'status': ending != null
        ? 'Финалы · ${endings.length} из 3'
        : confirmed
        ? 'Выбор редактора'
        : 'Выводы · $solved из 3',
    'started': started,
    'seen': seen.map((e) => e.id).toList(),
    'rows': [
      for (final r in rows)
        {
          'choice': r.choice,
          'proof': r.proof.map((e) => e.id).toList(),
          'mistakes': r.mistakes,
          'assisted': r.assisted,
          'solved': r.solved,
        },
    ],
    'interviewed': interviewed,
    'requested': requested,
    'confirmed': confirmed,
    'best': best,
    'endings': endings.map((e) => e.name).toList(),
    'ending': ending?.name,
  };

  factory MysteryCase.fromJson(Map<String, dynamic> json) {
    final game = MysteryCase();
    bool includes(dynamic list, String id) => list is List && list.contains(id);
    int bounded(dynamic n, int max) => n is int ? n.clamp(0, max) : 0;
    for (final cut in Cut.values) {
      if (includes(json['endings'], cut.name)) game.endings.add(cut);
    }
    game.best = bounded(json['best'], 3);
    if (json['started'] != true) return game;
    game.started = true;
    game.seen.addAll(
      Evidence.values.where((e) => includes(json['seen'], e.id)),
    );
    final data = json['rows'];
    if (data is List) {
      for (final item in data.take(game.rows.length)) {
        if (item is! Map) break;
        final row = game.active!;
        final choice = item['choice'];
        if (choice is int && choice >= 0 && choice < row.rule.options.length) {
          row.choice = choice;
        }
        row.proof.addAll(game.seen.where((e) => includes(item['proof'], e.id)));
        row.assisted = item['assisted'] == true;
        row.mistakes = bounded(item['mistakes'], 9999);
        row.solved = item['solved'] == true && row.correct;
        if (!row.solved) break;
      }
    }
    game.interviewed = json['interviewed'] == true;
    game.requested = json['requested'] == true;
    if (json['confirmed'] == true) game.answer();
    for (final cut in Cut.values) {
      if (json['ending'] == cut.name) game.finish(cut);
    }
    return game;
  }
}
