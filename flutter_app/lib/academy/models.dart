export '../learning/lesson.dart' show StudyLanguage, StudyWord;

enum SkillLevel {
  basic('Базовый', 'A1–A2', 'Простые вопросы и короткие ответы'),
  medium('Средний', 'B1', 'Объяснить ситуацию и договориться'),
  hard('Сложный', 'B2', 'Передать нюансы и обосновать выбор');

  const SkillLevel(this.title, this.code, this.description);
  final String title, code, description;
}

class Line {
  const Line(this.ru, this.text, this.word, this.meaning, this.cue);
  final String ru, text, word, meaning, cue;
}

const chapterTitles = [
  'В аэропорту',
  'Багаж и вещи',
  'В отеле',
  'В кафе',
  'Как добраться',
  'Знакомства',
  'В магазине',
  'Деньги и оплата',
  'Здоровье',
  'На работе',
  'Встречи и планы',
  'Премьера',
];

const chapterScenes = [
  'До вылета',
  'Чемодан пропал',
  'Ключ от номера',
  'Заказ на двоих',
  'По пути в центр',
  'Новые друзья',
  'В поисках подарка',
  'У кассы',
  'Визит к врачу',
  'Перед дедлайном',
  'Вечер свободен?',
  'Вечер в кино',
];

const lessonsPerChapter = 5;
const lessonCount = 60;
