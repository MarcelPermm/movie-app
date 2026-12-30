import 'package:flutter/material.dart';

enum Adventure {
  mystery(
    'Чужая неделя',
    'Детектив',
    'Один игрок',
    'В эфире слышен голос Ники. Но почему её место в зале пустует?',
    Icons.fingerprint_rounded,
    Color(0xFFFFBD79),
  ),
  parallel(
    'Параллельная жизнь',
    'Симулятор',
    'Один игрок',
    'Что изменится за месяц, если уехать в другой город?',
    Icons.alt_route_rounded,
    Color(0xFF75E3D1),
  ),
  alibi(
    'Алиби',
    'Для компании',
    'От двух игроков',
    'Придумайте легенду на двоих и выдержите раздельный допрос.',
    Icons.theater_comedy_outlined,
    Color(0xFFFF94A5),
  ),
  call(
    'Звонок из другой страны',
    'Языки',
    'EN · ES',
    'Прими звонок из обсерватории и спаси вечер с другом.',
    Icons.phone_in_talk_outlined,
    Color(0xFFABBEFF),
  ),
  twin(
    'Цифровой двойник',
    'Эксперимент',
    'На устройстве',
    'Сможет ли двойник угадать твой следующий выбор?',
    Icons.face_retouching_natural_outlined,
    Color(0xFFC8ACFF),
  ),
  rpg(
    'Жизнь как RPG',
    'Ролевая игра',
    'Твои дела',
    'Помоги замолчавшей радиостанции снова выйти в эфир.',
    Icons.radio_rounded,
    Color(0xFF9FE8A4),
  );

  const Adventure(this.title, this.genre, this.mode, this.hook, this.icon, this.tint);
  final String title, genre, mode, hook;
  final IconData icon;
  final Color tint;

  bool get onDevice => this == Adventure.twin || this == Adventure.parallel;
  Color get accent => HSLColor.fromColor(tint).withLightness(.32).toColor();
}
