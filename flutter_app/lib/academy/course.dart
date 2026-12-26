import 'models.dart';

part 'content/basic.dart';
part 'content/medium.dart';
part 'content/hard.dart';

/// Порядок глав и реплик — часть сохранённого прогресса курса.
/// Две языковые версии разделяют смысл, но не дословную структуру.
List<Line> course(StudyLanguage language, SkillLevel level) {
  final entries = switch (level) {
    SkillLevel.basic => _basic,
    SkillLevel.medium => _medium,
    SkillLevel.hard => _hard,
  };
  return [for (final pair in entries) pair.forLanguage(language)];
}

typedef _Phrase = (String text, String word, String cue);

class _Pair {
  final String ru;
  final String meaning;
  final _Phrase en;
  final _Phrase es;

  const _Pair(this.ru, this.meaning, this.en, this.es);

  Line forLanguage(StudyLanguage language) {
    final (text, word, cue) = language == StudyLanguage.en ? en : es;
    return Line(ru, text, word, meaning, cue);
  }
}
