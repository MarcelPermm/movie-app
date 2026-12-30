import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/adventures/alibi.dart';
import 'package:movie_app/adventures/alibi_round.dart';
import 'package:movie_app/theme.dart';

void main() {
  void agree(AlibiRound game) {
    game.answers[0].addAll([0, 0, game.reversed ? 1 : 0, 1, 0, 2]);
    game.answers[1].addAll([0, 0, game.reversed ? 0 : 1, 1, 0, 2]);
  }

  test(
    'Pronouns and sides refer to the same actor and side for both seatings',
    () {
      for (final reversed in [true, false]) {
        final game = AlibiRound(reversed: reversed);
        agree(game);
        expect(game.score, 6);
        for (int i = 0; i < 2; i++) {
          expect(game.translate(i, 1, 0), contains('свидетель А'));
          expect(game.translate(i, 2, game.answers[i][2]), 'У окон');
        }
        game.answers[1][1] = 1;
        game.answers[1][2] = game.answers[0][2];
        game.answers[1][3] = 2;
        game.answers[0][5] = game.answers[1][5] = 3;
        game.bets.addAll([2, 5]);
        expect(game.score, 3);
        expect(game.hits, 1);
        expect(game.ending, 'Два разных трамвая');
      }
    },
  );

  test(
    'The same passenger agrees fully, different passengers only match by role',
    () {
      final game = AlibiRound();
      agree(game);
      game.bets.addAll([3, 5]);
      game.answers[0][5] = game.answers[1][5] = 3;
      expect(game.verdict(5), Verdict.matched);
      expect(game.score, 6);
      game.answers[0][3] = 0;
      expect(game.verdict(3), Verdict.split);
      expect(game.verdict(5), Verdict.roleOnly);
      expect(game.score, 5);
      expect(game.hits, 1);
      game.answers[1][5] = 2;
      expect(game.verdict(5), Verdict.split);
      expect(game.score, 4);
      expect(game.hits, 2);
    },
  );

  test('An agreed lie contradicts a clue and counts for investigators', () {
    final game = AlibiRound(garden: true, cherry: true);
    agree(game);
    game.bets.addAll([0, 4]);
    expect(game.score, 4);
    expect(game.verdict(0), Verdict.conflict);
    expect(game.verdict(4), Verdict.conflict);
    expect(game.hits, 2);
    final extra = AlibiRound(surprise: 2, round: 1);
    agree(extra);
    expect(extra.verdict(3), Verdict.conflict);
    expect(extra.score, 5);
    expect(extra.sleeping, isFalse);
  });

  Future<void> mount(WidgetTester tester, bool team) async {
    final size = team ? const Size(1100, 710) : const Size(320, 640);
    AppTheme.notifier.value = team ? AppThemeId.paper : AppThemeId.classic;
    addTearDown(() => AppTheme.notifier.value = AppThemeId.glass);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: const TextScaler.linear(1.3),
          ),
          child: const AlibiScreen(),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    expect(target, findsOneWidget);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final team in [false, true]) {
    testWidgets(
      team
          ? 'Detectives bet on two conflicting clues'
          : '320px · Two witnesses seal independent forecasts and inspect their perspectives',
      (tester) async {
        await mount(tester, team);
        Future<void> press(String label) => tap(tester, label);
        if (team) await press('Со следователями');
        await press('Рассадка');
        if (team) {
          await press('Садовая линия');
          await press('Вишнёвый торт');
        }
        await press('Начать обсуждение');
        await press('Открыть происшествие');
        await press('Мы договорились');
        for (final role in ['А', 'Б']) {
          expect(find.text('Скрипачка'), findsNothing);
          expect(find.text('След лапы'), findsNothing);
          await press('Я — $role');
          for (final answer in [
            'Рыбный рынок',
            'Я',
            role == 'А' ? 'Слева' : 'Справа',
            'Скрипачка',
            'След лапы',
            'Кондуктор',
          ]) {
            await press(answer);
            if (answer == 'Я') {
              expect(find.textContaining('свидетель А.'), findsOneWidget);
              if (role == 'А') {
                tester.binding.handleAppLifecycleStateChanged(
                  AppLifecycleState.inactive,
                );
                await tester.pump();
                tester.binding.handleAppLifecycleStateChanged(
                  AppLifecycleState.resumed,
                );
                await tester.pumpAndSettle();
                expect(find.textContaining('свидетель А.'), findsNothing);
                await press('Продолжить · А');
                await tester.binding.handlePopRoute();
                await tester.pumpAndSettle();
                await press('Отмена');
              }
            }
            await press('Записать');
          }
          if (!team) await press('Расположение');
          await press('Закрыть показания');
        }
        if (team) {
          await press('Мы следователи');
          await press('Посадка');
          await press('След');
          await press('Ставки сделаны');
        }
        await press('Показать всем');
        for (int i = 0; i < 6; i++) {
          if (i == 1 || i == 2) {
            expect(find.text('Совпало'), findsNothing);
            await press('Показать как в вагоне');
          }
          expect(
            find.text(
              team && (i == 0 || i == 4) ? 'Противоречит улике' : 'Совпало',
            ),
            findsOneWidget,
          );
          await press(i == 5 ? 'К развязке' : 'Следующая пара');
        }
        expect(
          find.text(team ? 'Следователи · 2 из 2' : 'Вам можно доверить свечи'),
          findsOneWidget,
        );
        await press('Поменяться ролями');
        expect(find.text('Рассадка'), findsOneWidget);
        expect(find.text('Версия А'), findsNothing);
        await tester.tap(find.byTooltip('Начать заново'));
        await tester.pumpAndSettle();
        await press('Сначала');
        expect(find.text('Торт на последнем трамвае'), findsOneWidget);
      },
    );
  }
  testWidgets('Planning timer pauses when inactive and waits at zero', (
    tester,
  ) async {
    await mount(tester, true);
    await tap(tester, '90 секунд');
    await tap(tester, 'Рассадка');
    await tap(tester, 'Начать · 90 секунд');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 51));
    expect(find.text('Новая улика'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 46));
    expect(find.text('Новая улика'), findsOneWidget);
    await tester.pump(const Duration(seconds: 50));
    expect(find.text('Время вышло'), findsOneWidget);
    await tap(tester, 'Мы договорились');
    expect(find.text('Я — А'), findsOneWidget);
  });
}
