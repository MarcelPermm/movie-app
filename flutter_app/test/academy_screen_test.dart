import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/academy_screen.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/play.dart';
import 'package:movie_app/academy/progress.dart';
import 'package:movie_app/academy/topic_words.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/learning/lesson.dart' show Lesson;
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Academy a;
  const marker = ValueKey('academy-render');
  const preview = bool.fromEnvironment('PREVIEW_ACADEMY');
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    for (final f in {
      'Jost': 'Jost',
      'Manrope': 'Manrope',
      'Plex Sans': 'IBMPlexSans',
      'Prata': 'Prata',
      'MaterialIcons': 'MaterialIcons',
    }.entries) {
      final loader = FontLoader(f.key);
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final font = File(
          f.key == 'MaterialIcons'
              ? 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/${f.value}-$w.ttf',
        );
        if (font.existsSync()) loader.addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
        if (f.key == 'MaterialIcons') break;
      }
      await loader.load();
    }
  });
  setUp(() async {
    await LocalStore.clear();
    a = Academy(52);
  });
  tearDown(() {
    a.dispose();
    AppTheme.notifier.value = AppThemeId.glass;
  });

  Future<void> open(
    WidgetTester t,
    Size size, {
    AppThemeId theme = AppThemeId.classic,
    bool motion = false,
  }) async {
    AppTheme.notifier.value = theme;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: a,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: (context, child) => RepaintBoundary(
            key: marker,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: !motion),
              child: Stack(fit: StackFit.expand, children: [const AppBackdrop(), child!]),
            ),
          ),
          home: const Scaffold(body: AcademyScreen()),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 350));
    expect(t.takeException(), isNull);
  }

  Future<void> snap(WidgetTester t, String tag) async {
    if (!preview) return;
    await t.pump();
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(marker));
    await t.runAsync(() async {
      final image = await box.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/academy-$tag.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label).first;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('Диалоги без сети, испанский и смена темы на узком экране', (t) async {
    a.selectLanguage(StudyLanguage.es);
    await open(t, const Size(355, 780));
    await tap(t, 'Диалоги');
    await snap(t, 'talk-mobile');
    await tap(t, 'Подключить ИИ');
    await snap(t, 'talk-connect');
    await t.tap(find.byTooltip('Закрыть'));
    await t.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await t.enterText(find.byKey(const Key('dialogue-input')), 'Hola');
      await t.pump();
      await t.tap(find.byTooltip('Сверить с примером'));
      await t.pumpAndSettle();
      expect(find.text('Пример из курса'), findsNWidgets(i + 1));
      expect(t.takeException(), isNull);
    }
    expect(find.text('Все пять реплик готовы'), findsOneWidget);
    await tap(t, 'Следующая тема');
    expect(find.text('Чемодан пропал'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Ввод ответа и сравнение с примером на B1', (t) async {
    await open(t, const Size(1180, 780), theme: AppThemeId.glass);
    await tap(t, 'Диалоги');
    await snap(t, 'talk');
    await t.enterText(find.byKey(const Key('dialogue-input')), 'Yes, I have already checked in.');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    expect(find.text('Пример из курса'), findsOneWidget);
    await snap(t, 'talk-response');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('В каждой теме 100 разных слов и 4 уникальных ответа с одним верным', () {
    for (int ch = 0; ch < chapterTitles.length; ch++) {
      for (final level in SkillLevel.values) {
        final deck = topicDeck(ch, level);
        expect(deck, hasLength(100));
        expect(deck.first.level, level);
        expect(deck.map((w) => w.ru).toSet(), hasLength(100));
        for (final lang in StudyLanguage.values) {
          expect(deck.map((w) => w.word(lang)).toSet(), hasLength(100));
        }
        for (final word in deck) {
          final options = translations(deck, word);
          expect(options.toSet(), hasLength(4));
          expect(options.where((s) => s == word.ru), hasLength(1));
        }
      }
    }
  });

  testWidgets('Знаю требует проверки, незнакомое попадает в словарь, возврат к тесту', (t) async {
    await open(t, const Size(365, 780));
    await tap(t, 'В аэропорту');
    await tap(t, 'Тест на 100 слов');
    final deck = topicDeck(0, a.level);
    await tap(t, 'Знаю');
    expect(a.testResults(0), isEmpty);
    await snap(t, 'words-test');
    await tap(t, deck.first.ru);
    expect(a.testResults(0)[deck.first.id], isTrue);
    await tap(t, 'Дальше');
    await tap(t, 'Пока не знаю');
    expect(a.dueCount, 1);
    expect(a.deck.single.film, isFalse);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'В аэропорту');
    await tap(t, 'Тест на 100 слов');
    expect(find.text(deck[2].en), findsOneWidget);
    await tap(t, 'Знаю');
    final wrong = find
        .descendant(of: find.byType(OutlinedButton), matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data!)
        .firstWhere((s) => s != deck[2].ru);
    await tap(t, wrong);
    expect(a.testResults(0)[deck[2].id], isFalse);
    expect(a.dueCount, 2);
    final saved = Academy(52);
    expect(saved.testResults(0).length, 3);
    saved.selectLanguage(StudyLanguage.es);
    expect(saved.testResults(0), isEmpty);
    expect(saved.dueCount, 0);
    saved.dispose();
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Вход с B1, независимые уровни, старт в выбранной главе и выход', (t) async {
    await open(t, const Size(1210, 890));
    await snap(t, 'course');
    await tap(t, 'B1 · Средний');
    await snap(t, 'levels');
    await tap(t, 'B2  ·  Сложный');
    expect(a.level, SkillLevel.hard);
    await tap(t, 'Испанский');
    expect(a.level, SkillLevel.basic);
    await tap(t, 'Английский');
    expect(a.level, SkillLevel.hard);
    await tap(t, 'Премьера');
    await snap(t, 'chapter');
    await tap(t, 'Испытание главы');
    final play = t.widget<PlayScreen>(find.byType(PlayScreen));
    expect((play.index, play.level, play.language), (59, SkillLevel.hard, StudyLanguage.en));
    await t.tap(find.byTooltip('Завершить занятие'));
    await t.pumpAndSettle();
    expect(a.position, 59);
    expect(t.takeException(), isNull);
  });

  testWidgets('Две недели в дорогу, переключение языка только при старте', (t) async {
    await open(t, const Size(1050, 740));
    await tap(t, 'В дорогу');
    await tap(t, 'Испанский · A1–A2');
    expect(a.language, StudyLanguage.en);
    await tap(t, 'Начать подготовку');
    final lesson = t.widget<PlayScreen>(find.byType(PlayScreen));
    expect((lesson.language, lesson.index), (StudyLanguage.es, 0));
    await t.tap(find.byTooltip('Завершить занятие'));
    await t.pumpAndSettle();
    expect(a.language, StudyLanguage.es);
  });

  testWidgets('Словарь плеера, отработка ошибок и статистика', (t) async {
    final player = Lesson(52);
    player.translate(const StudyWord('ticket', 'билет'));
    await t.pump(Duration.zero);
    player.dispose();
    await a.finish(0, 7, 8, {0});
    await a.finish(1, 8, 8, {});
    await open(t, const Size(1150, 860));
    await tap(t, 'Словарь');
    await snap(t, 'vocab');
    await tap(t, 'Из плеера · 1');
    await tap(t, 'Тренировка · 1');
    await snap(t, 'practice');
    await tap(t, 'билет');
    await snap(t, 'practice-answer');
    await tap(t, 'Результат');
    await tap(t, 'К словарю');
    expect(a.xp, 53);
    await tap(t, 'Мои ошибки · 1');
    await tap(t, 'Тренировка · 1');
    await tap(t, 'Вписать слово');
    await t.enterText(find.byType(TextField), 'boarding pass');
    await tap(t, 'Проверить');
    await tap(t, 'Результат');
    await tap(t, 'К словарю');
    expect(a.deck.where((e) => e.missed), isEmpty);
    await tap(t, 'Прогресс');
    await snap(t, 'progress');
    await tap(t, '10 монет');
    await tap(t, 'Купить');
    expect((a.coins, a.accessory), (0, 1));
  });

  for (final theme in AppThemeId.values) {
    testWidgets('Курс, коллекция и словарь на узком экране ${theme.name}', (t) async {
      await open(t, const Size(338, 744), theme: theme);
      await snap(t, 'mobile-${theme.name}');
      await tap(t, 'ES');
      await tap(t, 'A1–A2');
      await tap(t, 'B1  ·  Средний');
      await tap(t, 'Прогресс');
      await tap(t, 'Словарь');
      await tap(t, 'Курс');
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Переход между курсом и коротким словарём с включённой анимацией', (t) async {
    await open(t, const Size(1130, 810), theme: AppThemeId.glass, motion: true);
    await snap(t, 'glass');
    for (final tab in ['Словарь', 'Курс', 'Прогресс', 'Словарь']) {
      await t.tap(find.text(tab).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      await t.pump(const Duration(milliseconds: 210));
      expect(t.takeException(), isNull);
    }
  });
}
