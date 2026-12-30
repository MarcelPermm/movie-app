import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/atlas/atlas_lessons.dart';
import 'package:movie_app/academy/atlas/atlas_state.dart';
import 'package:movie_app/academy/atlas/lessons_engine.dart';
import 'package:movie_app/academy/atlas/library.dart';
import 'package:movie_app/theme.dart';

void main() {
  AtlasWord custom(String id, String term, String meaning) =>
      AtlasWord(id: id, term: term, meaning: meaning, n: -1, l: 0);
  final one = custom('one', 'right', 'право');
  final two = custom('two', 'right', 'верно');
  final three = custom('three', 'correct', 'верно');
  final four = custom('four', 'left', 'лево');
  final five = custom('five', 'good', 'хорошо');
  final bank = [one, two, three, four, five];
  test('Варианты исключают альтернативные правильные ответы, письмо их принимает', () {
    final direct = AtlasQuestion(two, bank, direct: true);
    expect(direct.options, contains('верно'));
    expect(direct.options, isNot(contains('право')));
    final reverse = AtlasQuestion(three, bank, direct: false);
    expect(reverse.options, isNot(contains('right')));
    expect(reverse.accepts('  RIGHT ! '), isTrue);
    expect(reverse.accepts('Left'), isFalse);
    final es = custom('es', '¿Qué hora es?', 'Который час?');
    expect(AtlasQuestion(es, [es], direct: false).accepts('Que hora es'), isTrue);
    for (final lang in ['en', 'es']) {
      final all = atlasWords(lang);
      for (final word in all) {
        for (final direction in [true, false]) {
          final options = AtlasQuestion(word, all, direct: direction).options;
          expect(options.toSet(), hasLength(4));
          expect(options, contains(direction ? word.meaning : word.term));
        }
      }
    }
  });
  test('Одинаковый термин и одинаковые переводы не ломают пары, ошибки начисляются однократно', () {
    for (var seed = 0; seed < 10; seed++) {
      final set = AtlasPairs(bank, random: Random(seed));
      expect(set.pack, hasLength(3));
      expect(set.answer(1), isNull);
      set.select(0);
      expect(set.answer(set.order.indexOf(1)), (two, true));
      expect(set.pack.first, two);
      set.select(1);
      expect(set.answer(set.order.indexOf(2)), isNull);
      expect(set.answer(set.order.indexOf(1)), (one, false));
      set.select(2);
      expect(set.answer(set.order.indexOf(2)), (three, true));
      expect(set.done, isTrue);
      final reverse = AtlasPairs([two, three], random: Random(seed));
      reverse.select(1);
      expect(reverse.answer(reverse.order.indexOf(0)), (three, true));
      reverse.select(0);
      expect(reverse.answer(reverse.order.indexOf(0)), (two, true));
      expect(reverse.done, isTrue);
    }
  });
  for (final mobile in [true, false]) {
    testWidgets('${mobile ? 'Телефон' : 'ПК'} · микс, ввод, переворот, повтор и пары', (tester) async {
      tester.view.physicalSize = mobile ? const Size(320, 720) : const Size(1366, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AtlasState('en', 1, memory: true);
      const channel = MethodChannel('monkey/academy/speech');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'speak' ? false : null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      addTearDown(state.dispose);
      var words = state.topicWords(0).take(3).toList();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openAtlasLesson(context, state, words, 'Путешествия'),
                child: const Text('Старт'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> press(String label) => tap(find.text(label));
      await press('Старт');
      await press('Микс');
      final a = words.singleWhere((w) => find.text(w.term).evaluate().isNotEmpty);
      await press(a.meaning);
      expect(state.known(a.id), isTrue);
      await press('Дальше');
      final b = words.singleWhere((w) => find.text(w.meaning).evaluate().isNotEmpty);
      await press(b.term);
      expect(state.known(b.id), isTrue);
      await press('Дальше');
      await press('Подсказка');
      final c = words.singleWhere((w) => w.id != a.id && w.id != b.id);
      expect(find.text(c.meaning), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'oops');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(state.due(c.id), isTrue);
      await press('Итоги');
      expect(find.text('2 из 3'), findsOneWidget);
      await press('Повторить трудные · 1');
      await press(c.meaning);
      await press('Итоги');
      expect(state.todayCount, 3);
      expect(state.review, isEmpty);
      await press('К рассказу по теме');
      expect(find.text(atlasStory('en', 0).ru), findsOneWidget);
      await tap(find.byTooltip('Закрыть'));
      words = [a];
      await press('Старт');
      expect(find.text('Найди пары'), findsNothing);
      await press('Карточки');
      expect(find.text('Вспомнил'), findsNothing);
      await tap(find.byTooltip('Прослушать'));
      expect(find.textContaining('системный голос', findRichText: true), findsOneWidget);
      await press('Продолжить');
      await press(a.term);
      expect(find.text(a.meaning), findsOneWidget);
      await press('Ещё раз');
      expect(state.review.single.id, a.id);
      await press('Готово');
      await press('Старт');
      await press('По памяти');
      if (mobile) {
        tester.view.viewInsets = FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField), a.term);
      await press('Проверить');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await press('Итоги');
      expect(state.review, isEmpty);
      await press('Готово');
      words = state.topicWords(2).take(2).toList();
      await press('Старт');
      await press('Найди пары');
      await press(words[0].term);
      await press(words[1].meaning);
      await press(words[0].meaning);
      await press(words[1].term);
      await press(words[1].meaning);
      await press('Дальше');
      expect(find.text('1 из 2'), findsOneWidget);
      await press('Повторить трудные · 1');
      await press(words.first.term);
      await press('Вспомнил');
      expect(state.todayCount, 5);
      await press('Готово');
      words = [];
      await press('Старт');
      expect(find.textContaining('Ближайший повтор'), findsOneWidget);
      await press('Понятно');
      words = state.topicWords(3, allLevels: true).take(13).toList();
      await press('Старт');
      expect(find.textContaining('12 из 13'), findsOneWidget);
      await press('Карточки');
      for (var n = 0; n < 12; n++) {
        await press('Не помню');
      }
      expect(find.text('Повторить трудные · 12'), findsOneWidget);
      await press('Следующий набор');
      expect(find.text('Найди пары'), findsNothing);
      await press('Карточки');
      await press('Не помню');
      expect(state.review, hasLength(13));
      await press('Готово');
      expect(tester.takeException(), isNull);
    });
  }
}
