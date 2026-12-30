import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/academy_screen.dart';
import 'package:movie_app/academy/atlas/atlas_state.dart';
import 'package:movie_app/academy/atlas/library.dart';
import 'package:movie_app/academy/progress.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(121);
  });
  tearDown(() {
    LocalStore.bind(null);
  });
  test('Интервалы, повторная ошибка, полночь и цель', () {
    var now = DateTime(2026, 12, 31, 23, 59);
    final s = AtlasState('en', 1, clock: () => now, memory: true);
    addTearDown(s.dispose);
    final id = s.topicWords(0).first.id;
    s.pin(id);
    expect(s.due(id), isTrue);
    s.mark(id, true);
    s.mark(id, true);
    expect(s.todayCount, 1);
    expect(s.dueDate(id), '2027-01-01');
    for (final d in [3, 7, 14, 30, 60, 90, 90]) {
      now = DateTime.parse(s.dueDate(id));
      expect(s.due(id), isTrue);
      s.mark(id, true);
      expect(s.dueDate(id), s.day(d));
    }
    s.mark(id, false);
    expect(s.due(id), isTrue);
    expect(s.known(id), isFalse);
    s.pin(id);
    expect(s.due(id), isTrue);
  });
  test('Наборы, уникальные слова, копия V6, удаление и целостность', () async {
    final s = AtlasState('en', 1, memory: true);
    addTearDown(s.dispose);
    final base = s.words.length;
    final group = s.importSet(
      'На вокзале',
      'a train — поезд\nnight train — ночной поезд\nnight train = ночной поезд',
    );
    expect(s.words.length, base + 1);
    expect(s.members(group), hasLength(2));
    final id = s.words.first.id;
    s.mark(id, true);
    s.importSet('НА ВОКЗАЛЕ', 'night train\tночной поезд');
    expect(s.sets, hasLength(1));
    expect(s.known(id), isTrue);
    s.saveBook(0, 6, done: true);
    s.saveBook(0, 2);
    final before = s.toBackup();
    expect(
      () => s.importSet('Новый', 'a cat — кот\nwrong'),
      throwsFormatException,
    );
    expect(
      () => s.importSet('Новый', List.filled(101, 'a cat — кот').join('\n')),
      throwsFormatException,
    );
    expect(s.toBackup(), before);
    final bad = jsonDecode(before);
    bad['en']['books']['0']['pos'] = 42;
    expect(() => AtlasBackup.parse(jsonEncode(bad)), throwsFormatException);
    s.deleteWord(id);
    expect(s.members(group), hasLength(1));
    await s.restore(AtlasBackup.parse(before));
    expect(s.known(s.words.first.id), isTrue);
    expect(s.position(0), 2);
    expect(s.done(0), isTrue);
    expect(s.members(s.sets.keys.first), hasLength(2));
    s.deleteSet(s.sets.keys.first);
    expect(s.words.length, base + 1);
  });
  test('Изменения с других устройств, два языка и смена владельца', () async {
    final s = AtlasState('en', 1), es = AtlasState('es', 0);
    addTearDown(s.dispose);
    addTearDown(es.dispose);
    final word = s.saveWord('night owl', 'сова');
    s.mark(word, true);
    es.setGoal(12);
    await Future<void>.delayed(Duration.zero);
    final copy = AtlasState('en', 1);
    addTearDown(copy.dispose);
    expect(copy.known(word), isTrue);
    expect(es.byId(word), isNull);
    expect(es.goal, 12);
    final next = LifeStore.atlas;
    next['en']['goal'] = 18;
    await LocalStore.writeMap('organizer::u121', {
      'atlasV6': next,
    }, fromServer: true);
    LocalStore.progressInstalled.value++;
    expect(copy.goal, 18);
    LocalStore.bind(211);
    s.setGoal(3);
    expect(LifeStore.atlas, isEmpty);
    expect(s.byId(word), isNull);
  });
  for (final width in [320, 390, 1024, 1440]) {
    testWidgets('Языки, темы, рассказ и свой набор на $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width.toDouble(), 844);
      addTearDown(t.view.reset);
      final academy = Academy(121);
      addTearDown(academy.dispose);
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: academy,
          child: MaterialApp(
            theme: buildAppTheme(),
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const Scaffold(body: AcademyScreen()),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> hit(String name) async {
        final el = find.text(name).first;
        expect(el, findsOneWidget, reason: name);
        await t.ensureVisible(el);
        await t.pumpAndSettle();
        await t.tap(el);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: name);
      }

      await hit('Цель дня');
      await hit('12 слов');
      expect(find.text('0 из 12'), findsOneWidget);
      await hit('6 слов');
      await hit('Ко всем темам');
      await hit(atlasTopics[11]);
      await hit('Рассказ');
      expect(find.text(atlasStory('en', 11).ru), findsWidgets);
      Navigator.of(t.element(find.byType(Dialog).last)).pop();
      await t.pumpAndSettle();
      await hit('Рассказы');
      expect(find.text(atlasStory('en', 0).title), findsWidgets);
      await hit('Словарь');
      await hit('Создать набор из списка');
      await hit('Пример · 12 фраз о сериалах');
      await hit('Сохранить набор');
      expect(find.text('Найдено · 12'), findsOneWidget);
      await hit('Учить выборку');
      expect(find.textContaining('Карточки'), findsWidgets);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
