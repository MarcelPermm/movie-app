import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/course.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/play.dart';
import 'package:movie_app/academy/play_round.dart';
import 'package:movie_app/theme.dart';

void main() {
  test('Все уроки можно пройти, при возобновлении порядок заданий тот же', () {
    for (final language in StudyLanguage.values) {
      for (final level in SkillLevel.values) {
        final lines = course(language, level);
        for (final (i, line) in lines.indexed) {
          final scenario = '${language.name} ${level.name} ${i + 1}';
          expect(gapText(line), contains('_____'), reason: '$scenario · ${line.word} · ${line.text}');
          final turns = lessonTurns(lines, i);
          expect(turns.map((t) => t.kind), unorderedEquals(Exercise.values), reason: scenario);
          expect(lessonTurns(lines, i).map((t) => t.choices), turns.map((t) => t.choices));
          if ((i + 1) % lessonsPerChapter == 0) {
            expect(turns.map((t) => t.row).toSet(), hasLength(lessonsPerChapter));
          }
          for (final turn in turns) {
            if (turn.kind == Exercise.pairs) {
              expect(turn.pairs, hasLength(3));
              expect(turn.rightColumn, unorderedEquals(turn.pairs));
              expect(turn.rightColumn, isNot(equals(turn.pairs)));
            } else if (turn.kind == Exercise.puzzle) {
              expect(turn.choices, unorderedEquals(turn.solution.split(RegExp(r'\s+'))));
            } else {
              expect(turn.choices.where(turn.accepts), hasLength(1), reason: scenario);
              expect(turn.choices, hasLength(turn.kind == Exercise.blitz ? 2 : 3));
            }
          }
        }
      }
    }
    expect(normalAnswer(' ¡  Sí! '), 'sí');
    expect(normalAnswer('Sí'), isNot(normalAnswer('si')));
  });

  const language = StudyLanguage.es;
  const level = SkillLevel.basic;
  final courseLines = course(language, level);
  int completions = 0;
  int score = 0;
  final checkpoints = <int>[];
  Set<int> missed = {};
  Future<void> open(
    WidgetTester tester, {
    int index = 0,
    int step = 0,
    double width = 390,
    double scale = 1,
    bool failOnce = false,
    bool allDone = false,
  }) async {
    completions = 0;
    checkpoints.clear();
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
          child: Stack(fit: StackFit.expand, children: [const AppBackdrop(), child!]),
        ),
        home: PlayScreen(
          key: ValueKey(index),
          language: language,
          level: level,
          index: index,
          accessory: 1,
          startCorrect: step,
          startStep: step,
          startMissed: const {},
          hasNext: () => !allDone,
          chapterDone: () => allDone,
          onStep: (step, correct, errors) => checkpoints.add(step),
          onComplete: (correct, total, errors) async {
            completions++;
            if (failOnce && completions == 1) throw StateError('Ошибка записи');
            score = correct;
            missed = errors;
            return 42;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String key) => tap(tester, find.byKey(ValueKey(key)));

  Future<void> solvePuzzle(WidgetTester tester, AcademyTurn turn) async {
    final tiles = [...turn.choices];
    for (final word in turn.solution.split(RegExp(r'\s+'))) {
      final index = tiles.indexOf(word);
      tiles[index] = '';
      await press(tester, 'tile-$index');
    }
    await press(tester, 'academy-submit');
  }

  testWidgets('Все восемь заданий, повтор ошибки, очки начисляются один раз', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('monkey/academy/speech'),
      (_) async => false,
    );
    await open(tester);
    for (final turn in lessonTurns(courseLines, 0)) {
      switch (turn.kind) {
        case Exercise.pairs:
          for (final id in turn.pairs) {
            await press(tester, 'word-$id');
            await press(tester, 'meaning-$id');
          }
        case Exercise.puzzle:
          await solvePuzzle(tester, turn);
        case Exercise.gap:
          await tap(tester, find.text('Ввести с клавиатуры'));
          await tester.enterText(find.byType(TextField), turn.solution);
          await tester.pumpAndSettle();
          await press(tester, 'academy-submit');
        default:
          if (turn.kind == Exercise.blitz) await tap(tester, find.text('Без таймера'));
          if (turn.kind == Exercise.listening) {
            await tap(tester, find.text('Послушать'));
            expect(find.textContaining('испанский голос'), findsOneWidget);
            expect(find.text(courseLines[turn.row].text), findsOneWidget);
          }
          final index = turn.choices.indexWhere((s) => turn.accepts(s) != (turn.kind == Exercise.dialogue));
          await press(tester, 'choice-$index');
          await press(tester, 'academy-submit');
      }
      await press(tester, 'academy-submit');
    }
    expect(checkpoints, [1, 2, 3, 4, 5, 6, 7]);
    expect(completions, 1);
    expect(score, 7);
    expect(missed, {0});
    expect(find.text('+42 XP'), findsOneWidget);
    await tap(tester, find.text('Повторить ошибки'));
    await tester.enterText(find.byType(TextField), courseLines.first.word);
    await tester.pumpAndSettle();
    await press(tester, 'academy-submit');
    await press(tester, 'academy-submit');
    expect(find.text('Ошибки разобраны!'), findsOneWidget);
    expect(completions, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Возобновление, ошибка записи и повторное сохранение', (tester) async {
    await open(tester, index: 4, step: 7, width: 1180, failOnce: true);
    await solvePuzzle(tester, lessonTurns(courseLines, 4).last);
    expect(find.text('Сохранить ещё раз'), findsOneWidget);
    await press(tester, 'academy-submit');
    await press(tester, 'academy-submit');
    expect(score, 8);
    expect(find.text('Испытание пройдено!'), findsOneWidget);
    expect(find.text('Следующий урок'), findsOneWidget);
  });

  testWidgets('Последний пройденный урок может быть в середине курса', (tester) async {
    await open(tester, index: 14, step: 7, allDone: true);
    await solvePuzzle(tester, lessonTurns(courseLines, 14).last);
    await press(tester, 'academy-submit');
    expect(find.text('Глава пройдена!'), findsOneWidget);
    expect(find.text('Следующий урок'), findsNothing);
  });

  testWidgets('Узкий экран, крупный шрифт и отключаемый блиц без штрафа', (tester) async {
    final turns = lessonTurns(courseLines, 1);
    final step = turns.indexWhere((e) => e.kind == Exercise.blitz);
    await open(tester, index: 1, step: step, width: 320, scale: 1.4);
    await tester.pump(const Duration(seconds: 16));
    expect(find.text('Без таймера'), findsOneWidget);
    expect(checkpoints, isEmpty);
    await press(tester, 'choice-0');
    await press(tester, 'academy-submit');
    expect(checkpoints, [step + 1]);
  });

  testWidgets('Крупный текст и все типы упражнений на узком телефоне', (tester) async {
    final before = AppTheme.notifier.value;
    addTearDown(() => AppTheme.notifier.value = before);
    final turns = lessonTurns(courseLines, 4);
    for (final (step, turn) in turns.indexed) {
      await tester.pumpWidget(const SizedBox());
      AppTheme.notifier.value = AppThemeId.values[step % AppThemeId.values.length];
      await open(tester, index: 4, step: step, width: 320, scale: 1.3);
      if (turn.kind == Exercise.pairs) {
        await press(tester, 'word-${turn.pairs.first}');
        await press(tester, 'meaning-${turn.pairs.last}');
        expect(find.textContaining('Попробуй другую пару'), findsOneWidget);
        expect(checkpoints, isEmpty);
        for (final row in turn.pairs) {
          await press(tester, 'meaning-$row');
          await press(tester, 'word-$row');
        }
        expect(checkpoints, [step + 1]);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
