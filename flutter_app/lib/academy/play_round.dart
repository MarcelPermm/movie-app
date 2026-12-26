import 'dart:math';

import 'models.dart';

enum Exercise { dialogue, translation, puzzle, gap, pairs, blitz, listening, meaning }

/// Апострофы и пунктуация в конце фразы не влияют на ответ.
/// Ударения сохраняем: «si» и «sí» имеют разные значения.
String normalAnswer(String s) => s
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll(RegExp(r'[¿¡!?.…,:;«»"]'), '')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ');

String gapText(Line line) {
  final word = RegExp.escape(line.word);
  final pattern = RegExp(
    r'(^|[^\p{L}\p{N}])' + word + r'(?=$|[^\p{L}\p{N}])',
    unicode: true,
    caseSensitive: false,
  );
  return line.text.replaceFirstMapped(pattern, (m) => '${m[1]}_____');
}

/// Задания воспроизводимы при возврате к сохранённому шагу.
/// [row] и [pairs] — индексы в курсе, а не номера кнопок на экране.
class AcademyTurn {
  final Exercise kind;
  final int row;
  final String solution;
  final List<String> choices;
  final List<int> pairs;
  final List<int> rightColumn;
  final String blitzMeaning;

  const AcademyTurn(
    this.kind,
    this.row,
    this.solution,
    this.choices, {
    this.pairs = const [],
    this.rightColumn = const [],
    this.blitzMeaning = '',
  });

  bool accepts(String answer) => normalAnswer(answer) == normalAnswer(solution);
}

List<T> _scramble<T>(List<T> input, Random rng) {
  final items = [...input]..shuffle(rng);
  if (items.length > 1 && items.first == input.first) {
    items.add(items.removeAt(0));
  }
  return items;
}

/// Каждая пятая встреча проверяет всю главу. Промежуточные занятия
/// чередуют тренировки новой реплики с повторением знакомых фраз.
List<AcademyTurn> lessonTurns(List<Line> lines, int index) {
  final start = index ~/ lessonsPerChapter * lessonsPerChapter;
  final boss = (index + 1) % lessonsPerChapter == 0;
  final rng = Random(2347 * index + 49);
  final chapter = List.generate(lessonsPerChapter, (i) => start + i);
  final known = chapter.where((i) => i < index).toList()..shuffle(rng);
  final order = [
    Exercise.translation,
    Exercise.pairs,
    Exercise.gap,
    Exercise.listening,
    Exercise.blitz,
    Exercise.meaning,
  ]..shuffle(rng);
  final kinds = [Exercise.dialogue, ...order, Exercise.puzzle];
  final result = <AcademyTurn>[];
  for (final (step, kind) in kinds.indexed) {
    final row = switch (kind) {
      Exercise.dialogue || Exercise.puzzle => index,
      _ when boss => chapter[(step - 1) % lessonsPerChapter],
      // В первом уроке нет пройденных реплик. Две следующие фразы
      // показываем в контексте, без требования написать их по памяти.
      Exercise.meaning when known.isEmpty => chapter[1],
      Exercise.translation when known.isEmpty => chapter[2],
      _ when known.isNotEmpty && step.isEven => known[(step ~/ 2) % known.length],
      _ => index,
    };
    result.add(makeTurn(lines, row, kind, rng));
  }
  return result;
}

AcademyTurn makeTurn(List<Line> lines, int row, Exercise kind, Random rng) {
  final line = lines[row];
  final start = row ~/ lessonsPerChapter * lessonsPerChapter;
  final others = [
    for (var i = start; i < start + lessonsPerChapter; i++)
      if (i != row) i,
  ]..shuffle(rng);
  final pool = [
    row,
    ...others,
    for (var i = 0; i < lines.length; i++)
      if (i < start || i >= start + lessonsPerChapter) i,
  ];

  if (kind == Exercise.puzzle) {
    final words = line.text.trim().split(RegExp(r'\s+'));
    return AcademyTurn(kind, row, line.text, _scramble(words, rng));
  }
  if (kind == Exercise.pairs) {
    final selected = <int>[];
    for (final i in pool) {
      if (selected.any(
        (j) =>
            normalAnswer(lines[j].word) == normalAnswer(lines[i].word) ||
            normalAnswer(lines[j].meaning) == normalAnswer(lines[i].meaning),
      )) {
        continue;
      }
      selected.add(i);
      if (selected.length == 3) break;
    }
    selected.shuffle(rng);
    return AcademyTurn(kind, row, '', const [], pairs: selected, rightColumn: _scramble(selected, rng));
  }
  if (kind == Exercise.blitz) {
    final alt = pool
        .where(
          (i) =>
              normalAnswer(lines[i].meaning) != normalAnswer(line.meaning) &&
              normalAnswer(lines[i].word) != normalAnswer(line.word),
        )
        .firstOrNull;
    final matches = alt == null || rng.nextBool();
    return AcademyTurn(kind, row, matches ? 'Верно' : 'Неверно', const [
      'Верно',
      'Неверно',
    ], blitzMeaning: matches ? line.meaning : lines[alt].meaning);
  }

  String label(Line value) => switch (kind) {
    Exercise.dialogue || Exercise.translation => value.text,
    Exercise.gap => value.word,
    Exercise.listening => value.ru,
    Exercise.meaning => value.meaning,
    _ => throw StateError('Для этого задания нет списка ответов'),
  };
  final answers = <String>[];
  for (final i in pool) {
    final answer = label(lines[i]);
    if (answers.any((s) => normalAnswer(answer) == normalAnswer(s))) continue;
    if (i != row &&
        (normalAnswer(line.text) == normalAnswer(lines[i].text) ||
            normalAnswer(line.ru) == normalAnswer(lines[i].ru))) {
      continue;
    }
    answers.add(answer);
    if (answers.length == 3) break;
  }
  return AcademyTurn(kind, row, label(line), answers..shuffle(rng));
}
