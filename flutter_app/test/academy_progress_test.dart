import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/progress.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/learning/lesson.dart' show Lesson;
import 'package:shared_preferences/shared_preferences.dart';

/// Lesson записывает слова в фоне. Ожидаем сигнал об окончании записи,
/// не привязывая тест к длительности сохранения или числу микрозадач.
Future<void> _changeBank(void Function() change) async {
  final saved = Completer<void>();
  void onSaved() => saved.complete();
  Lesson.bankRevision.addListener(onSaved);
  try {
    change();
    await saved.future.timeout(const Duration(seconds: 2));
  } finally {
    Lesson.bankRevision.removeListener(onSaved);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const uid = 17;
  const en = StudyLanguage.en;
  const es = StudyLanguage.es;
  const ticket = StudyWord('ticket', 'билет', 'Have you got your ticket?');
  late DateTime now;

  Academy start([int? user = uid]) {
    final a = Academy(user, clock: () => now);
    addTearDown(a.dispose);
    return a;
  }

  final disk = <String, Object>{};
  bool failWrite = false;
  setUp(() async {
    // Эмулируем запись на устройстве, включая исключение при нехватке места.
    failWrite = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async {
        switch (call.method) {
          case 'getAll':
            return disk;
          case 'clear':
            disk.clear();
          case 'remove':
            disk.remove(call.arguments['key']);
          case 'setString':
            if (failWrite) throw PlatformException(code: 'no-space');
            disk[call.arguments['key']] = call.arguments['value'];
          default:
            throw MissingPluginException();
        }
        return true;
      },
    );
    await LocalStore.init();
    await LocalStore.clear();
    now = DateTime(2028, 2, 28, 23, 58);
  });

  test('Профили и языки раздельны, уровни делят XP, но у каждого свой маршрут', () async {
    final a = start();
    expect((a.language, a.level), (en, SkillLevel.medium));
    await a.finish(0, 8, 8, {});
    a.selectLevel(SkillLevel.hard);
    expect((a.done, a.position, a.xp, a.coins), (0, 0, 26, 5));
    expect(a.count(SkillLevel.medium), 1);
    expect(a.deck, isEmpty);
    await a.finish(3, 6, 8, {3});
    expect(a.deck.single.id, 'hard/3');
    a.selectLanguage(es);
    expect((a.level, a.done, a.xp, a.coins, a.streak), (SkillLevel.basic, 0, 0, 0, 0));
    await a.finish(7, 5, 8, {});
    a.open(18);
    expect((a.language, a.done, a.xp, a.coins), (en, 0, 0, 0));
    expect(a.deck, isEmpty);
    await a.finish(0, 1, 8, {0});
    a.open(uid);
    expect((a.language, a.level, a.score(7)), (es, SkillLevel.basic, 63));
    a.selectLanguage(en);
    expect((a.level, a.position, a.score(3), a.xp), (SkillLevel.hard, 4, 75, 48));
    a.selectLevel(SkillLevel.medium);
    expect((a.score(0), a.score(3), a.position), (100, null, 1));
    expect(a.deck.single.missed, isFalse);
  });

  test('Черновик и незавершённый шаг переживают перезапуск, завершение очищает черновик', () async {
    final first = start()
      ..selectLanguage(es)
      ..selectLevel(SkillLevel.hard);
    await first.finish(1, 6, 8, {1});
    first.checkpoint(0, 4, 3, {0, 2});
    await Future<void>.delayed(Duration.zero);
    await (await SharedPreferences.getInstance()).reload();
    final restored = start();
    expect((restored.language, restored.level, restored.position), (es, SkillLevel.hard, 0));
    final draft = restored.draft(0);
    expect((draft.step, draft.correct), (4, 3));
    expect(draft.missed, {0, 2});
    expect(restored.draft(1).step, 0);
    expect(restored.deck.single.lesson, 1);
    await restored.finish(0, 7, 8, draft.missed);
    final next = start();
    expect(next.position, 2);
    expect(next.done, 2);
    expect(next.draft(0).step, 0);
    expect(next.draft(0).missed, isEmpty);
    await next.finish(lessonCount - 1, 8, 8, {});
    expect(next.position, 2);
  });

  test('Награда выдаётся один раз, пересдача повышает только лучший балл и статистику', () async {
    final a = start();
    expect(await a.finish(0, 4, 8, {0}), 18);
    expect((a.score(0), a.xp, a.coins), (50, 18, 5));
    expect(await a.finish(0, 8, 8, {}), 0);
    expect(await a.finish(0, 3, 8, {0}), 0);
    expect((a.done, a.score(0), a.xp, a.coins), (1, 100, 18, 5));
    expect((a.attempts, a.hits, a.activity(a.today)), (24, 15, 3));
    for (var i = 1; i < 4; i++) {
      await a.finish(i, 8, 8, {});
    }
    expect((a.chapterCount(0), a.cards), (4, 0));
    expect(await a.finish(4, 8, 8, {}), 36);
    expect((a.chapterCount(0), a.cards, a.coins), (5, 1, 30));
    expect(await a.finish(4, 8, 8, {}), 0);
    expect(a.coins, 30);
  });

  test('Монеты списываются только при покупке, экипировка сохраняется', () async {
    final a = start()..wear(3);
    expect((a.accessory, a.coins, a.owned(3)), (0, 0, false));
    for (int i = 0; i < 15; i++) {
      await a.finish(i, 8, 8, {});
    }
    expect(a.coins, 90);
    for (int i = 1; i <= 3; i++) {
      final before = a.coins;
      a.wear(i);
      expect(a.accessory, i);
      expect(a.owned(i), isTrue);
      expect(a.coins, before - prices[i]);
    }
    await Future<void>.delayed(Duration.zero);
    final restored = start();
    expect((restored.accessory, restored.coins), (3, 5));
    restored.wear(0);
    restored.wear(1);
    expect((restored.accessory, restored.coins), (1, 5));
    restored.selectLanguage(es);
    expect((restored.accessory, restored.owned(1)), (0, false));
  });

  test('Серия дней проходит через полночь, 29 февраля и пропуск дня', () async {
    final a = start();
    expect((a.streak, a.longest), (0, 0));
    await a.finish(0, 8, 8, {});
    await a.finish(1, 8, 8, {});
    expect((a.streak, a.longest, a.activity(a.today)), (1, 1, 2));
    now = DateTime(2028, 2, 29, 0, 3);
    expect(a.streak, 1);
    await a.recall(a.deck.first, true);
    expect((a.streak, a.longest), (2, 2));
    now = DateTime(2028, 3, 1, 23, 59);
    expect(a.streak, 2);
    now = DateTime(2028, 3, 2);
    expect((a.streak, a.longest), (0, 2));
    await a.finish(2, 7, 8, {2});
    final restored = start();
    expect((restored.streak, restored.longest), (1, 2));
  });

  test('Ошибки идут первыми, повторение через 1, 3, 7, 14, 30 дней, затем снова 30', () async {
    final a = start();
    await a.finish(4, 7, 8, {1});
    expect(a.deck.map((e) => e.lesson), [1, 4]);
    expect(a.deck.first.missed, isTrue);
    expect(a.deck.last.due, a.today + 1);
    expect(a.deck.first.term.example, isNotEmpty);
    Recall card() => a.deck.singleWhere((e) => e.lesson == 1);
    int stage = 0;
    for (final delay in [1, 3, 7, 14, 30, 30]) {
      expect(card().due, a.today);
      expect(await a.recall(card(), true), 3);
      if (stage < 5) stage++;
      expect((card().stage, card().due, card().missed), (stage, a.today + delay, false));
      expect(await a.recall(card(), true), 0);
      expect((card().stage, card().due), (stage, a.today + delay));
      now = DateTime(now.year, now.month, now.day + delay);
    }
    final restored = start();
    final saved = restored.deck.singleWhere((e) => e.lesson == 1);
    expect((saved.stage, saved.due), (5, restored.today));
    expect(await restored.recall(saved, false), 0);
    expect((restored.deck.first.stage, restored.deck.first.missed), (0, true));
    expect(await restored.recall(restored.deck.first, true), 3);
    expect(await restored.recall(restored.deck.singleWhere((e) => e.lesson == 1), false), 0);
    expect(await restored.recall(restored.deck.first, true), 0);
    expect(restored.coins, 10);
  });

  test('Повторная ошибка на уроке не открывает вторую награду за ту же карточку за день', () async {
    final a = start();
    await a.finish(0, 7, 8, {0});
    expect(await a.recall(a.deck.single, true), 3);
    await a.finish(0, 7, 8, {0});
    expect(a.deck.single.missed, isTrue);
    expect(await a.recall(a.deck.single, true), 0);
    expect(a.xp, 27);
  });

  test('Сбой сохранения не теряет черновик, повтор начисляет ровно одну награду', () async {
    final a = start();
    a.checkpoint(4, 7, 6, {2});
    await Future<void>.delayed(Duration.zero);
    failWrite = true;
    await expectLater(a.finish(4, 7, 8, {2}), throwsA(isA<PlatformException>()));
    expect(a.failed, isTrue);
    final cached = start();
    expect((cached.done, cached.xp, cached.draft(4).step), (0, 0, 7));
    expect((a.position, a.draft(4).step, a.draft(4).missed.single), (4, 7, 2));
    expect((a.done, a.xp, a.coins, a.hits, a.attempts, a.streak, a.longest), (0, 0, 0, 0, 0, 0, 0));
    expect(a.deck, isEmpty);
    failWrite = false;
    expect(await a.finish(4, 7, 8, {2}), 34);
    expect(a.failed, isFalse);
    await (await SharedPreferences.getInstance()).reload();
    final restored = start();
    expect((restored.done, restored.xp, restored.coins, restored.attempts), (1, 34, 10, 8));
  });

  test('Слово из плеера обновляет колоду, ошибка и исправление записываются в словарь', () async {
    final a = start();
    final player = Lesson(uid);
    addTearDown(player.dispose);
    await _changeBank(() => player.translate(ticket));
    expect(a.deck.single.film, isTrue);
    expect(a.deck.single.term.meaning, 'билет');
    expect(await a.recall(a.deck.single, false), 0);
    expect(Lesson.bank(uid, en).single['missed'], isTrue);
    expect(a.deck.single.missed, isTrue);
    expect(await a.recall(a.deck.single, true), 3);
    expect(Lesson.bank(uid, en).single['missed'], isFalse);
    expect(a.deck.single.due, a.today + 1);
    a.selectLanguage(es);
    expect(a.deck, isEmpty);
    a.selectLanguage(en);
    a.selectLevel(SkillLevel.basic);
    expect(a.deck.single.term.word, 'ticket');
    await _changeBank(() => player.toggle(ticket));
    expect(a.deck, isEmpty);
  });

  test('Выход сбрасывает сессию и кэш, при следующем входе возвращает только свои слова и курс', () async {
    final session = Session(
      ledger: LocalLedger(read: (_) => null, write: (_, _) {}),
    );
    addTearDown(session.dispose);
    final a = start(null);
    session.addListener(() => a.open(session.userId));
    await session.signIn({'id': uid});
    await LocalStore.writeMap('cache::details::u17', {'title': 'film'});
    final player = Lesson(uid);
    addTearDown(player.dispose);
    await _changeBank(() => player.record(ticket, false));
    final saved = a.deck.single;
    a.selectLanguage(es);
    final spanish = Lesson(uid)..language = es;
    addTearDown(spanish.dispose);
    await _changeBank(() => spanish.translate(const StudyWord('cine', 'кино')));
    await a.finish(0, 8, 8, {});
    await session.signOut();
    expect(LocalStore.readMap('cache::details::u17'), isNull);
    expect((a.xp, a.done), (0, 0));
    expect(a.deck, isEmpty);
    expect(await a.recall(saved, true), 0);
    await session.signIn({'id': 18});
    expect(a.deck, isEmpty);
    expect(a.done, 0);
    await session.signOut();
    await session.signIn({'id': uid});
    expect((a.language, a.done, a.xp), (es, 1, 26));
    expect(a.deck.singleWhere((e) => e.film).term.word, 'cine');
    a.selectLanguage(en);
    expect((a.deck.single.term.word, a.deck.single.missed), ('ticket', true));
  });
}
