import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/party_games.dart';
import 'package:movie_app/games/party_rounds.dart';
import 'package:movie_app/theme.dart';

void main() {
  test('Карточки не повторяются до исчерпания, ходы идут по кругу', () {
    for (final pack in identityPacks.keys) {
      final round = IdentityRound(12, pack, random: Random(92));
      final seen = <String>{};
      for (int i = 0; i < identityPacks[pack]!.length; i++) {
        round.draw();
        expect(seen.add(round.answer!), isTrue);
      }
      for (int i = 0; i < 12; i++) {
        round.draw();
        expect(round.guesser, i);
        expect(round.host, (i + 1) % 12);
        round.finish(i.isEven);
        expect(round.answer, isNull);
      }
      expect(round.complete, isTrue);
      expect(round.results.where((v) => v).length, 6);
    }
  });
  test('Шпион может спастись одним ответом только при верном обвинении', () {
    for (int n = 3; n <= 12; n++) {
      for (final pack in spyPlaces.keys) {
        final r = SpyRound(n, pack, random: Random(n), previous: spyPlaces[pack]!.first);
        expect(r.place, isNot(spyPlaces[pack]!.first));
        r.guess(r.place);
        for (int i = 0; i < n; i++) {
          expect(r.cast(i), isFalse);
          expect(r.outcome, isNull);
          expect(r.totals, isEmpty);
          expect(r.cast(i == r.spy ? (i + 1) % n : r.spy), isTrue);
        }
        expect(r.outcome, SpyOutcome.lastChance);
        expect(r.totals[r.spy], n - 1);
        expect(r.cast(0), isFalse);
        r.guess(n.isEven ? r.place : r.places.first);
        r.guess(r.place);
        expect(r.outcome, n.isEven ? SpyOutcome.guessed : SpyOutcome.caught);
      }
    }
  });
  test('Равенство и ошибочное обвинение завершают раунд без подсказки', () {
    final a = SpyRound(3, spyPlaces.keys.first);
    for (final i in [1, 2, 0]) {
      a.cast(i);
    }
    expect(a.outcome, SpyOutcome.tied);
    final b = SpyRound(4, spyPlaces.keys.first);
    final innocent = (b.spy + 1) % 4;
    for (int i = 0; i < 4; i++) {
      b.cast(i == innocent ? b.spy : innocent);
    }
    expect(b.outcome, SpyOutcome.wrongSuspect);
  });
  Future<void> open(WidgetTester t, Widget game, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildAppTheme(), home: game));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label);
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 340));
  }

  Future<void> leave(WidgetTester t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
  }

  testWidgets('Своё слово скрывается при сворачивании, на передаче и в итогах', (t) async {
    await open(t, const WhoAmIScreen(), const Size(320, 580));
    for (int i = 0; i < 2; i++) {
      await t.tap(find.byTooltip('Меньше игроков'));
      await t.pumpAndSettle();
    }
    await tap(t, 'Начать круг');
    expect(find.text('Игрок 2'), findsOneWidget);
    await tap(t, 'Открыть карточку');
    await tap(t, 'Загадать своё');
    const secret = 'Адмирал Бурундук';
    await t.enterText(find.byType(TextField), secret);
    await t.pump();
    await tap(t, 'Использовать');
    expect(find.text(secret), findsOneWidget);
    await leave(t);
    expect(find.text(secret, skipOffstage: false), findsNothing);
    await tap(t, 'Открыть карточку');
    expect(find.text(secret), findsOneWidget);
    await tap(t, 'Спрятать слово');
    expect(find.text(secret, skipOffstage: false), findsNothing);
    expect(find.text('Игрок 1'), findsOneWidget);
    await tap(t, 'Запустить таймер');
    expect(find.text(secret), findsNothing);
    await tap(t, 'Угадано!');
    await tap(t, 'Открыть карточку');
    await tap(t, 'Спрятать слово');
    await tap(t, 'Запустить таймер');
    await t.pump(const Duration(seconds: 61));
    expect(find.text('Время вышло'), findsOneWidget);
    await tap(t, 'Не угадали');
    expect(find.text('Угадано 1 из 2'), findsOneWidget);
    expect(find.text(secret, skipOffstage: false), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Шпион проходит тайную раздачу, обсуждение, закрытое голосование и отгадку', (t) async {
    await open(t, const SpyScreen(), const Size(1200, 800));
    await tap(t, 'Раздать роли');
    int spy = -1;
    String? place;
    for (int i = 0; i < 4; i++) {
      expect(find.text('Игрок ${i + 1}'), findsOneWidget);
      await tap(t, 'Открыть роль');
      if (find.text('Вы шпион').evaluate().isNotEmpty) {
        expect(spy, -1);
        spy = i;
        for (final p in spyPlaces.values.first) {
          expect(find.text(p, skipOffstage: false), findsNothing);
        }
      } else {
        final found = spyPlaces.values.first.singleWhere((p) => find.text(p).evaluate().isNotEmpty);
        place ??= found;
        expect(place, found);
      }
      if (i == 0) {
        await leave(t);
        expect(find.text('Открыть роль'), findsOneWidget);
        await tap(t, 'Открыть роль');
      }
      await tap(t, 'Скрыть роль');
      expect(find.text('Вы шпион', skipOffstage: false), findsNothing);
      if (place != null) expect(find.text(place, skipOffstage: false), findsNothing);
    }
    expect(spy, greaterThanOrEqualTo(0));
    await tap(t, 'Начать обсуждение');
    await tap(t, 'Другой вопрос');
    await t.pump(const Duration(minutes: 5));
    for (int i = 0; i < 4; i++) {
      expect(find.text('Игрок ${i + 1}'), findsOneWidget);
      await tap(t, 'Открыть бюллетень');
      expect(find.text('Игрок ${i + 1}'), findsNothing);
      final target = i == spy ? (i + 1) % 4 : spy;
      await tap(t, 'Игрок ${target + 1}');
      await tap(t, 'Подтвердить голос');
      expect(find.byType(ChoiceChip, skipOffstage: false), findsNothing);
    }
    await tap(t, 'Попробовать угадать');
    await tap(t, place!);
    await tap(t, 'Ответить');
    expect(find.text('Победил шпион'), findsOneWidget);
    await tap(t, 'Новый раунд');
    expect(find.text(place, skipOffstage: false), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  for (final game in [const SpyScreen(), const WhoAmIScreen()]) {
    for (final size in [const Size(320, 540), const Size(650, 320), const Size(1440, 850)]) {
      testWidgets('${game.runtimeType}, $size, полная компания', (t) async {
        await open(t, game, size);
        for (int i = 0; i < 8; i++) {
          final button = find.byTooltip('Больше игроков');
          await t.ensureVisible(button);
          await t.pumpAndSettle();
          await t.tap(button);
          await t.pump();
        }
        expect(find.text('Игроков · 12'), findsOneWidget);
        await tap(t, game is SpyScreen ? 'Раздать роли' : 'Начать круг');
        await tap(t, game is SpyScreen ? 'Открыть роль' : 'Открыть карточку');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
