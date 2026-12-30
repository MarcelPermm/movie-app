import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/atlas/atlas_lessons.dart';
import 'package:movie_app/academy/atlas/atlas_state.dart';
import 'package:movie_app/academy/atlas/library.dart';
import 'package:movie_app/theme.dart';

void main() {
  for (final lang in ['en', 'es']) {
    test('$lang · 216 слов, три уровня и подсказки для каждого из 12 рассказов', () {
      final words = atlasWords(lang);
      expect(words.map((w) => w.id).toSet(), hasLength(216));
      expect(words.map((w) => w.term).toSet(), hasLength(216));
      expect(atlasTopics, hasLength(12));
      for (final level in atlasLevels) {
        expect(List.generate(12, (n) => atlasStory(lang, n)).where((s) => s.level == level), hasLength(4));
      }
      for (var n = 0; n < atlasTopics.length; n++) {
        final s = atlasStory(lang, n);
        expect(s.lines, hasLength(6));
        expect(s.answers.toSet(), hasLength(3));
        final bank = words.where((w) => w.n == n).toList();
        for (var level = 0; level < 3; level++) {
          expect(bank.where((w) => w.level == level), hasLength(6));
        }
        final seen = <String>{};
        for (final line in s.lines) {
          expect(line.$1, isNotEmpty);
          expect(line.$2, isNotEmpty);
          var end = 0;
          for (final h in atlasHighlights(line.$1, bank)) {
            expect(h.start, greaterThanOrEqualTo(end));
            end = h.end;
            expect(line.$1.substring(h.start, h.end).toLowerCase(), h.word.term.toLowerCase());
            seen.add(h.word.id);
          }
        }
        expect(seen.length, greaterThanOrEqualTo(3), reason: s.title);
      }
    });
    testWidgets('$lang · чтение по фразам, сохранение, весь текст, ответ и переход в урок', (tester) async {
      tester.view.physicalSize = lang == 'en' ? const Size(320, 700) : const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AtlasState(lang, 1, memory: true);
      addTearDown(state.dispose);
      var n = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  TextButton(onPressed: () => openAtlasStory(context, state, n), child: const Text('Читать')),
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
      for (; n < 12; n++) {
        final s = atlasStory(lang, n);
        await press('Читать');
        expect(find.text(s.ru), findsOneWidget);
        await press('Перевод');
        expect(find.text(s.lines.first.$2), findsOneWidget);
        await press('Дальше · 1 / 6');
        expect(state.position(n), 1);
        if (n == 0) {
          await tap(find.byTooltip('Закрыть'));
          await press('Читать');
          expect(find.text('Дальше · 2 / 6'), findsOneWidget);
        }
        await tap(find.byTooltip('Предыдущая фраза'));
        await press('Весь текст');
        final bank = state.topicWords(n, allLevels: true);
        final row = s.lines.indexWhere((l) => atlasHighlights(l.$1, bank).isNotEmpty);
        final h = atlasHighlights(s.lines[row].$1, bank).first;
        await tap(find.byKey(ValueKey('phrase-$row-${h.start}')));
        expect(find.text(h.word.meaning), findsOneWidget);
        await tap(find.byTooltip('В словарь'));
        expect(state.isPinned(h.word.id), isTrue);
        await press('Вопрос по тексту');
        await press(s.answers[2]);
        expect(state.done(n), isFalse);
        expect(find.text('Подумай ещё'), findsOneWidget);
        await press(s.answers[0]);
        expect(state.done(n), isTrue);
        expect(find.text(s.why), findsOneWidget);
        if (n == 0) {
          await press('Учить слова темы');
          expect(find.text('Как тренироваться?'), findsOneWidget);
          await tap(find.byTooltip('Закрыть'));
        } else {
          await press('Готово');
        }
        expect(tester.takeException(), isNull);
      }
      expect(List.generate(12, state.done), everyElement(isTrue));
    });
  }
  test('Вложенная фраза не перекрывает целую и не цепляет части слова', () {
    final bank = atlasWords('es').where((w) => w.n == 1).toList();
    final hits = atlasHighlights('Pedir la cuenta.', bank);
    expect(hits.single.word.term, 'pedir la cuenta');
    expect(atlasHighlights('Unos pianOsmanos.', atlasWords('es')), isEmpty);
  });
}
