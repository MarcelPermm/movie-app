import '../academy/models.dart';

enum CallPhase {
  waiting,
  lina,
  plan,
  review,
  ringing,
  sam,
  wrongDoor,
  wrongTime,
  clarify,
  ending,
  desk,
  deskEarly,
  deskDoor,
  done,
}

enum Booking {
  early(
    'Пустое соседнее кресло',
    'Сеанс начался в 19:15. Сэм подошёл через пять минут, но двери уже закрылись.',
  ),
  talk(
    'Две минуты',
    'Обсуждение закончилось в 21:05. Вы дошли до остановки в 21:17 и увидели огни уезжающего автобуса.',
  ),
  stars(
    'Два места под звёздами',
    'Вы нашли друг друга у синих дверей. Под куполом зажглись кольца Сатурна. В 20:55 вы вышли, в 21:07 были на остановке. В запасе восемь минут!',
  ),
  tomorrow(
    'Дождь закончится',
    'Оба билета в силе. Завтра позвоните Лине и спросите, откроют ли телескоп. Может, увидите настоящий Сатурн!',
  );

  const Booking(this.title, this.caption);
  final String title, caption;
}

class Phrase {
  const Phrase(this.en, this.es, this.ru);
  final String en, es, ru;
  String inLanguage(StudyLanguage language) => language == StudyLanguage.en ? en : es;
}

enum Say {
  times(Phrase('What time can we go?', '¿A qué hora podemos ir?', 'Во сколько мы можем прийти?')),
  walk(
    Phrase(
      'Our last bus leaves at nine fifteen. How long is the walk to the stop?',
      'El último autobús sale a las nueve y cuarto. ¿Cuánto se tarda en llegar a la parada?',
      'Последний автобус в 21:15. Сколько идти до остановки?',
    ),
  ),
  friend(
    Phrase(
      "My friend can't get here until seven twenty. Can we come in late?",
      'Mi amigo llega a las siete y veinte. ¿Podemos entrar tarde?',
      'Друг придёт только в 19:20. Можно войти позже?',
    ),
  ),
  finish(
    Phrase(
      'When does the later show finish?',
      '¿A qué hora termina la segunda sesión?',
      'Когда закончится второй сеанс?',
    ),
  ),
  entrance(Phrase('Where should we meet?', '¿Dónde quedamos?', 'Где нам встретиться?')),
  catchBus(
    Phrase(
      'Can we catch the bus if we stay for the talk?',
      '¿Podemos tomar el autobús después de la charla?',
      'Успеем на автобус, если останемся на обсуждение?',
    ),
  ),
  exit(
    Phrase(
      'Could we leave right after the show, before the talk?',
      '¿Podemos salir antes de la charla?',
      'Можно уйти сразу после показа, до обсуждения?',
    ),
  ),
  repeat(
    Phrase(
      'Sorry, did you say fifteen or fifty? Could you say the times slowly?',
      'Perdón, ¿quince o cincuenta? Más despacio, por favor.',
      'Простите, пятнадцать или пятьдесят? Повторите помедленнее.',
    ),
  ),
  early(
    Phrase(
      'Two for seven fifteen, please.',
      'Dos para las siete y cuarto, por favor.',
      'Два билета на 19:15, пожалуйста.',
    ),
  ),
  talk(
    Phrase(
      "We'll take the later show and stay for the talk.",
      'Vamos a la segunda sesión y a la charla.',
      'Придём на второй сеанс и останемся на обсуждение.',
    ),
  ),
  stars(
    Phrase(
      "Two for seven fifty. We'll leave before the talk.",
      'Dos para las siete y cincuenta. Salimos antes de la charla.',
      'Два билета на 19:50. Уйдём до обсуждения.',
    ),
  ),
  tomorrow(
    Phrase(
      'Could we use our tickets tomorrow instead?',
      '¿Podemos usar las entradas mañana?',
      'Можно прийти по нашим билетам завтра?',
    ),
  ),
  fix(
    Phrase(
      'I booked the early show. Let me change it.',
      'Tengo entradas para la primera sesión. Voy a cambiarlas.',
      'У нас билеты на первый сеанс. Сейчас поменяю.',
    ),
  ),
  alone(
    Phrase(
      "Sorry, it's too late. I'll see you after the show.",
      'Lo siento, es tarde. Nos vemos después de la sesión.',
      'Извини, уже поздно. Увидимся после сеанса.',
    ),
  ),
  skip(
    Phrase(
      "No. Let's skip the talk.",
      'No. Mejor salimos antes de la charla.',
      'Нет. Давай уйдём до обсуждения.',
    ),
  ),
  stay(
    Phrase(
      "Yes, let's stay for the talk.",
      'Sí, nos quedamos para la charla.',
      'Да, останемся на обсуждение.',
    ),
  ),
  oldDoor(
    Phrase(
      "Wait at the old dome. We'll leave at eight fifty-five.",
      'Espera en la entrada del telescopio. Salimos a las ocho y cincuenta y cinco.',
      'Жди у старого купола. Уйдём в 20:55.',
    ),
  ),
  meet(
    Phrase(
      'Meet me at the blue door by the clock. We leave at eight fifty-five.',
      'En la puerta azul, junto al reloj. Salimos a las ocho y cincuenta y cinco.',
      'Жду у синей двери рядом с часами. Уйдём в 20:55.',
    ),
  ),
  late(
    Phrase(
      'Wait at the blue door. We leave at nine oh five.',
      'Espera en la puerta azul. Salimos a las nueve y cinco.',
      'Жди у синей двери. Уйдём в 21:05.',
    ),
  ),
  next(Phrase('No, keep tomorrow evening free.', 'No, nos vemos mañana.', 'Нет, увидимся завтра вечером.')),
  offerEarly(
    Phrase('We have seats at seven fifteen.', 'Hay plazas a las siete y cuarto.', 'Есть места на 19:15.'),
  ),
  offerLate(
    Phrase('We have seats at seven fifty.', 'Hay plazas a las siete y cincuenta.', 'Есть места на 19:50.'),
  ),
  blue(
    Phrase(
      'Come to the blue door by the clock.',
      'Ven a la puerta azul, junto al reloj.',
      'Подходи к синей двери у часов.',
    ),
  ),
  dome(
    Phrase('Use the old dome entrance.', 'Entra por la puerta del telescopio.', 'Заходи через старый купол.'),
  );

  const Say(this.line);
  final Phrase line;
}

const questions = [
  Say.times,
  Say.walk,
  Say.friend,
  Say.finish,
  Say.entrance,
  Say.catchBus,
  Say.exit,
  Say.repeat,
];
const bookings = {
  Say.early: Booking.early,
  Say.talk: Booking.talk,
  Say.stars: Booking.stars,
  Say.tomorrow: Booking.tomorrow,
};

const _welcome = Phrase(
  "Hi, this is Lina from the observatory. We can't use the telescope tonight because of the rain. Would you like two seats in the planetarium instead?",
  'Hola, soy Lina del observatorio. Llueve. Hoy no podemos usar el telescopio. ¿Quieres dos entradas para el planetario?',
  'Привет, это Лина из обсерватории. Из-за дождя телескоп сегодня закрыт. Предложить вам два места в планетарии?',
);

const _answers = {
  Say.times: Phrase(
    'We have seats at seven fifteen or seven fifty. We close the doors when the show starts.',
    'Hay plazas a las siete y cuarto o a las siete y cincuenta. Cerramos las puertas al empezar.',
    'Есть места на 19:15 и 19:50. В начале сеанса двери закрываются.',
  ),
  Say.repeat: Phrase(
    'First, seven fifteen. One five. Then seven fifty. Five zero. Both this evening.',
    'Primero, siete y quince. Uno, cinco. Después, siete y cincuenta. Cinco, cero. Las dos sesiones son por la tarde.',
    'Первый в 19:15. Один, пять. Второй в 19:50. Пять, ноль. Оба сегодня вечером.',
  ),
  Say.friend: Phrase(
    "I'm afraid not. You can both make the later show.",
    'No, lo siento. Los dos podéis llegar a la segunda sesión.',
    'К сожалению, нет. На второй сеанс вы оба успеете.',
  ),
  Say.finish: Phrase(
    "The stars go dark at eight fifty-five. Then there's a short talk until nine oh five.",
    'La película termina a las ocho y cincuenta y cinco. Después hay una charla hasta las nueve y cinco.',
    'Звёзды погаснут в 20:55. Потом короткое обсуждение до 21:05.',
  ),
  Say.walk: Phrase(
    "The side exit is closed because of the rain. It's a twelve-minute walk from the main exit.",
    'La salida lateral está cerrada por la lluvia. Son doce minutos a pie desde la salida principal.',
    'Из-за дождя боковой выход закрыт. От главного до остановки 12 минут пешком.',
  ),
  Say.catchBus: Phrase(
    "No, you'd get there at nine seventeen. If you leave before the talk, you'll get there at nine oh seven.",
    'No, llegáis a las nueve y diecisiete. Sin la charla, llegáis a las nueve y siete.',
    'Нет, вы придёте в 21:17. Если уйдёте до обсуждения, будете на остановке в 21:07.',
  ),
  Say.exit: Phrase(
    "Yes. I'll give you seats near the main exit.",
    'Sí. Hay dos sitios cerca de la salida principal.',
    'Да. Дам вам места рядом с главным выходом.',
  ),
  Say.entrance: Phrase(
    'Meet at the blue door by the clock. The old dome entrance is closed.',
    'En la puerta azul, junto al reloj. La entrada del telescopio está cerrada.',
    'Встречайтесь у синей двери рядом с часами. Вход у старого купола закрыт.',
  ),
};

const _confirmation = {
  Booking.early: Phrase(
    'The doors close at seven fifteen. Is that okay?',
    'Cerramos a las siete y cuarto. ¿Está bien?',
    'Двери закроются в 19:15. Вас это устроит?',
  ),
  Booking.talk: Phrase(
    "The side exit is closed. After the talk you'll get to the bus stop at nine seventeen.",
    'La salida lateral está cerrada. Después de la charla llegáis a la parada a las nueve y diecisiete.',
    'Боковой выход закрыт. Если останетесь на обсуждение, придёте на остановку в 21:17.',
  ),
  Booking.stars: Phrase(
    "I'll give you seats by the main exit. The show ends at eight fifty-five.",
    'Hay dos sitios junto a la salida principal. La sesión termina a las ocho y cincuenta y cinco.',
    'Дам вам места у главного выхода. Показ закончится в 20:55.',
  ),
  Booking.tomorrow: Phrase(
    'Of course. Keep both tickets.',
    'Claro. Guarda las dos entradas.',
    'Конечно. Сохраните оба билета.',
  ),
};

const _sam = {
  Booking.early: Phrase(
    "I'm here. Why are the doors locked?",
    'Ya estoy aquí. ¿Por qué está cerrada la puerta?',
    'Я на месте. Почему двери заперты?',
  ),
  Booking.talk: Phrase(
    'If we stay, can we still catch the bus?',
    'Si nos quedamos, ¿llegamos al autobús?',
    'Если останемся, успеем на автобус?',
  ),
  Booking.stars: Phrase(
    'Shall I wait at the old dome? And when do we leave?',
    '¿Te espero en la entrada del telescopio? ¿A qué hora salimos?',
    'Ждать тебя у старого купола? И во сколько уходим?',
  ),
  Booking.tomorrow: Phrase('Should I come tonight?', '¿Voy esta noche?', 'Мне сегодня приходить?'),
};

class CallStory {
  CallStory();
  StudyLanguage language = StudyLanguage.en;
  CallPhase phase = CallPhase.waiting;
  Set<Say> asked = {};
  Say? last;
  Booking? booking;

  bool get desk => phase.index >= CallPhase.desk.index;
  bool get withSam => switch (phase) {
    CallPhase.sam || CallPhase.wrongDoor || CallPhase.wrongTime => true,
    _ => false,
  };
  SkillLevel get level => language == StudyLanguage.es ? SkillLevel.basic : SkillLevel.medium;
  String get speaker => desk
      ? 'Посетитель'
      : withSam
      ? 'Сэм'
      : 'Лина';

  Phrase get line => switch (phase) {
    CallPhase.review => _confirmation[booking]!,
    CallPhase.sam => _sam[booking]!,
    CallPhase.wrongDoor => const Phrase(
      "It's locked. Could you check?",
      'Está cerrada. ¿Puedes preguntar?',
      'Здесь заперто. Можешь уточнить?',
    ),
    CallPhase.wrongTime => const Phrase(
      'Is that before or after the talk?',
      '¿Antes o después de la charla?',
      'Это до или после обсуждения?',
    ),
    CallPhase.clarify => const Phrase(
      'Meet at the blue door by the clock. Leave at eight fifty-five, before the talk.',
      'Quedad en la puerta azul, junto al reloj. Salid a las ocho y cincuenta y cinco, antes de la charla.',
      'Встречайтесь у синей двери рядом с часами. Уходите в 20:55, до обсуждения.',
    ),
    CallPhase.desk => const Phrase(
      'Is there a show after seven thirty?',
      '¿Hay una sesión después de las siete y media?',
      'Есть сеанс после 19:30?',
    ),
    CallPhase.deskEarly => const Phrase(
      'I can only get there at seven thirty.',
      'Llego a las siete y media.',
      'Я подойду только к 19:30.',
    ),
    CallPhase.deskDoor =>
      last == Say.dome
          ? const Phrase(
              "It's closed. Where should I go?",
              'Está cerrada. ¿Adónde voy?',
              'Закрыто. Куда мне идти?',
            )
          : const Phrase('Perfect! Where should I go?', '¡Perfecto! ¿Adónde voy?', 'Отлично! Куда мне идти?'),
    _ => _answers[last] ?? _welcome,
  };

  List<Say> get choices => switch (phase) {
    CallPhase.lina => [
      ...questions.where((q) => !asked.contains(q) && q != Say.repeat),
      ...questions.where((q) => asked.contains(q) && q != Say.repeat),
      Say.repeat,
    ],
    CallPhase.plan => bookings.keys.toList(),
    CallPhase.sam => switch (booking!) {
      Booking.early => [Say.fix, Say.alone],
      Booking.talk => [Say.skip, Say.stay],
      Booking.stars => [Say.oldDoor, Say.meet, Say.late],
      Booking.tomorrow => [Say.next],
    },
    CallPhase.desk || CallPhase.deskEarly => [Say.offerEarly, Say.offerLate],
    CallPhase.deskDoor => [Say.blue, Say.dome],
    _ => const [],
  };

  void ask(Say question) {
    if (!questions.contains(question)) return;
    phase = CallPhase.lina;
    asked.add(question);
    if (question == Say.repeat) asked.add(Say.times);
    last = question;
  }

  void say(Say choice) {
    if (!choices.contains(choice)) return;
    if (questions.contains(choice)) return ask(choice);
    if (bookings.containsKey(choice)) {
      booking = bookings[choice];
      phase = CallPhase.review;
      return;
    }
    if (choice == Say.skip) booking = Booking.stars;
    if (desk) last = choice;
    phase = switch (choice) {
      Say.fix => CallPhase.plan,
      Say.skip => CallPhase.sam,
      Say.oldDoor => CallPhase.wrongDoor,
      Say.late => CallPhase.wrongTime,
      Say.offerEarly => CallPhase.deskEarly,
      Say.offerLate || Say.dome => CallPhase.deskDoor,
      Say.blue => CallPhase.done,
      _ => CallPhase.ending,
    };
  }

  void confirm() {
    if (phase == CallPhase.review) phase = CallPhase.ringing;
  }

  String get status => switch (phase) {
    CallPhase.waiting => 'Входящий звонок',
    CallPhase.lina || CallPhase.plan || CallPhase.review => 'Звонок 1 из 2',
    CallPhase.ending || CallPhase.done => 'Финал',
    _ => desk ? 'За стойкой' : 'Звонок 2 из 2',
  };
  Map<String, dynamic> snapshot() => {
    'status': status,
    'language': language.name,
    'phase': phase.name,
    'asked': [for (final q in asked) q.name],
    if (last != null) 'last': last!.name,
    if (booking != null) 'booking': booking!.name,
  };

  factory CallStory.restore(Map<String, dynamic> doc) {
    final story = CallStory();
    story.language = StudyLanguage.values.asNameMap()[doc['language']] ?? StudyLanguage.en;
    story.phase = CallPhase.values.asNameMap()[doc['phase']] ?? CallPhase.waiting;
    story.booking = Booking.values.asNameMap()[doc['booking']];
    if (story.phase.index >= CallPhase.review.index && !story.desk && story.booking == null) {
      return CallStory();
    }
    final asked = doc['asked'];
    if (asked is List) story.asked = questions.where((q) => asked.contains(q.name)).toSet();
    story.last = Say.values.asNameMap()[doc['last']];
    return story;
  }
}
