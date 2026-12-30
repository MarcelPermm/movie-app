import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/adventures/mystery.dart';
import 'package:movie_app/adventures/mystery_case.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'Extra notes still solve each deduction but never earn a precision star',
    () {
      final game = MysteryCase()
        ..started = true
        ..seen.addAll(Evidence.values);
      for (final row in game.rows) {
        row
          ..choice = row.rule.answer
          ..proof.addAll(Evidence.values);
        expect(row.check(), isNull);
        expect(row.solved, isTrue);
        expect(row.precise, isFalse);
        expect(row.proof.length, Evidence.values.length);
        final assisted = CaseRow(row.rule)
          ..choice = row.rule.answer
          ..proof.addAll(row.rule.proof)
          ..assisted = true;
        expect(assisted.check(), isNull);
        expect(assisted.precise, isFalse);
      }
      final restored = MysteryCase.fromJson(game.toJson());
      expect(restored.solved, 3);
      expect(restored.score, 0);
    },
  );

  test('A chair is no proof of a recording and access is not an alibi', () {
    final game = MysteryCase()..started = true;
    final source = game.active!
      ..choice = 1
      ..proof.addAll({Evidence.take, Evidence.chair});
    expect(source.check(), contains('пуска'));
    expect(game.solved, 0);
    source.proof.add(Evidence.log);
    expect(source.check(), null);
    expect(source.precise, isFalse);
    final operator = game.active!
      ..choice = 3
      ..proof.addAll({Evidence.log, Evidence.shift});
    expect(operator.check(), isNotNull);
    operator.proof.add(Evidence.square);
    operator.proof.remove(Evidence.log);
    expect(operator.check(), isNotNull);
    operator.proof.add(Evidence.log);
    expect(operator.check(), isNull);
    final address = game.active!
      ..choice = 1
      ..proof.add(Evidence.refund);
    expect(address.check(), contains('отменён'));
    address
      ..choice = 0
      ..proof.addAll({Evidence.tickets, Evidence.chair});
    expect(address.check(), isNull);
    game.answer();
    game.finish(Cut.private);
    expect(game.confirmed, isFalse);
    expect(game.ending, isNull);
    game.requested = true;
    game.answer();
    expect(game.confirmed, isTrue);
    expect(game.score, 0);
  });

  test(
    'Progress survives JSON, rejects missing evidence and keeps endings on replay',
    () {
      final original = MysteryCase()
        ..started = true
        ..requested = true
        ..seen.addAll(Evidence.values);
      for (final row in original.rows) {
        row
          ..choice = row.rule.answer
          ..proof.addAll(row.rule.proof);
        expect(row.check(), isNull);
      }
      original.answer();
      for (final cut in Cut.values) {
        original.finish(cut);
      }
      final save = jsonDecode(jsonEncode(original.toJson()));
      final game = MysteryCase.fromJson(save);
      expect(game.score, 3);
      expect(game.ending, Cut.later);
      final next = game.restart();
      expect(next.solved, 0);
      expect(next.best, 3);
      expect(next.endings, Cut.values.toSet());
      expect(next.ending, isNull);
      save['seen'].remove('К2');
      final corrupt = MysteryCase.fromJson(save);
      expect(corrupt.solved, 0);
      expect(corrupt.ending, isNull);
      expect(corrupt.confirmed, isFalse);
    },
  );

  testWidgets(
    'Leaving the board restores only this account’s selected theory',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStore.init();
      addTearDown(() => LocalStore.bind(null));
      Future<void> open(int user) async {
        await tester.pumpWidget(const SizedBox.shrink());
        LocalStore.bind(user);
        await tester.pumpWidget(
          MaterialApp(theme: buildAppTheme(), home: const MysteryScreen()),
        );
        await tester.pumpAndSettle();
      }

      await open(1001);
      for (final label in [
        'Посмотреть фото из зала',
        'Архивный дубль от 16 июня',
      ]) {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      await open(1002);
      expect(find.text('Девятый ряд'), findsOneWidget);
      await open(1001);
      expect(find.text('Что прозвучало в 19:18?'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    },
  );

  testWidgets(
    '320px paper · investigate, request verification, visit three endings and reset',
    (tester) async {
      AppTheme.notifier.value = AppThemeId.paper;
      addTearDown(() => AppTheme.notifier.value = AppThemeId.glass);
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.3),
            ),
            child: const MysteryScreen(),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final target = find.text(label);
        expect(target, findsOneWidget);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Посмотреть фото из зала');
      expect(find.textContaining('Кресла 12 нет'), findsOneWidget);
      expect(
        find.textContaining('без подсказок и лишних документов'),
        findsOneWidget,
      );
      await tap('Игровые звонки');
      await tap('Лёша · билетёр');
      await tap('Ты был у пульта?');
      await tap('К доске');
      expect(find.textContaining('Пётр попросит назвать зал'), findsOneWidget);
      await tap('Архивный дубль от 16 июня');
      await tap('Открыть архив');
      await tap('К1 · Репетиции');
      await tap('К делу');
      await tap('В архив · Кино');
      await tap('К2 · Журнал эфира');
      await tap('К делу');
      await tap('К доске');
      await tap('Проверить');
      await tap('Вера');
      await tap('К2 · Журнал эфира');
      await tap('Открыть архив');
      await tap('Задачи');
      await tap('З2 · Дежурство');
      await tap('К делу');
      await tap('В архив · Задачи');
      await tap('З3 · Выездной эфир');
      await tap('К делу');
      await tap('К доске');
      await tap('Проверить');
      await tap('Малый зал Дома речников в 19:35');
      await tap('Открыть архив');
      await tap('З1 · Доставка кресла');
      await tap('К делу');
      await tap('В архив · Задачи');
      await tap('Бюджет');
      await tap('Б1 · Два билета');
      await tap('К делу');
      await tap('К доске');
      await tap('Проверить');
      expect(find.text('Подтверждено Никой'), findsNothing);
      await tap('Позвонить Петру');
      await tap('Малый, 19:18');
      expect(find.textContaining('Пётр не нашёл'), findsOneWidget);
      await tap('Малый, 19:35');
      await tap('К доске');
      expect(
        find.textContaining('Пётр передал записку. Ника на связи.'),
        findsOneWidget,
      );
      await tap('К ответу Ники');
      expect(find.text('Подтверждено Никой'), findsOneWidget);
      for (final cut in Cut.values) {
        await tap(cut.choice);
        expect(find.text(cut.title), findsOneWidget);
        if (cut != Cut.later) await tap('Другой монтаж');
      }
      await tap('С начала');
      await tap('Отмена');
      expect(find.text(Cut.later.title), findsOneWidget);
      await tap('С начала');
      await tester.tap(find.text('С начала').last);
      await tester.pumpAndSettle();
      expect(find.text('Девятый ряд'), findsOneWidget);
      expect(find.textContaining('Финалов открыто · 3 из 3'), findsOneWidget);
    },
  );
}
