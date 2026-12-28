import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/academy_screen.dart';
import 'package:movie_app/academy/dialogue.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/progress.dart';
import 'package:movie_app/academy/topic_words.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/games/battleship_game.dart';
import 'package:movie_app/games/game_artwork.dart';
import 'package:movie_app/games/games_screen.dart';
import 'package:movie_app/games/games_common.dart';
import 'package:movie_app/learning/lesson.dart';
import 'package:movie_app/learning/study_bar.dart';
import 'package:movie_app/learning/video_captions.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  late Academy a;
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(81);
    a = Academy(81);
  });
  tearDown(() {
    a.dispose();
    LocalStore.bind(null);
  });
  Future<void> open(WidgetTester t, Widget page, {double width = 390}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 850);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: a,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (ctx, child) =>
              MediaQuery(data: MediaQuery.of(ctx).copyWith(disableAnimations: true), child: child!),
          home: Scaffold(body: page),
        ),
      ),
    );
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, String label) async {
    final f = find.text(label).first;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('Касания переводят слово, запись хранит эпизод без ссылки на видео', (t) async {
    final key = GlobalKey<StudyBarState>();
    await t.runAsync(() => Lexicon.load(StudyLanguage.en));
    await open(
      t,
      SizedBox(
        height: 176,
        child: StudyBar(
          key: key,
          user: 81,
          language: StudyLanguage.en,
          episode: '2:5',
          title: 'Тестовая серия',
          season: 2,
          episodeNumber: 5,
          movieId: 88,
          source: 'no-stream',
          onHold: (_) {},
          onClose: () {},
        ),
      ),
    );
    key.currentState!.receive(const VideoCaption(81300, false, 'house'));
    await t.pumpAndSettle();
    await press(t, 'house');
    expect(a.savedCount, 0);
    await press(t, 'Сохранить слово');
    expect(a.movieReview.single.term.scene!.label, 'Тестовая серия · С2 · Э5 · 1:21');
    await press(t, 'house');
    await press(t, 'В словаре · продолжить');
    expect(a.savedCount, 1);
    expect(Lesson.scenes(81, StudyLanguage.es), isEmpty);
    expect(Lesson.scenes(82, StudyLanguage.en), isEmpty);
    expect(Lesson.scenes(81, StudyLanguage.en)['house']!.seekSource, isNull);
    await open(t, const AcademyToday());
    await t.tap(find.byType(AcademyToday));
    await t.pumpAndSettle();
    expect(find.text('Вписать слово'), findsOneWidget);
    await press(t, 'Вписать слово');
    await t.enterText(find.byType(TextField), 'house');
    await press(t, 'Проверить');
    await press(t, 'Результат');
    await press(t, 'Диалог с этими словами');
    expect(t.widget<DialogueScreen>(find.byType(DialogueScreen)).practiceWords, ['house']);
  });
  testWidgets('Подход по 10 слов заканчивается, продолжение с 11-го', (t) async {
    final words = topicDeck(0, a.level);
    for (final w in words.take(9)) {
      await a.testWord(0, w, true);
    }
    await open(t, const AcademyScreen());
    expect(t.getTopLeft(find.text('Из кино')).dy, lessThan(t.getTopLeft(find.text('Темы')).dy));
    await press(t, 'В аэропорту');
    await press(t, 'Тест на 100 слов');
    await press(t, 'Вписать слово');
    await t.enterText(find.byType(TextField), words[9].en);
    await press(t, 'Проверить');
    await press(t, 'Итог подхода');
    expect(a.testResults(0)[words[9].id], true);
    await press(t, 'Ещё 10 слов');
    expect(find.text(words[10].ru), findsOneWidget);
    expect(find.textContaining('Подход 2 из 10'), findsOneWidget);
  });
  testWidgets('Новый разговор не отключает подключённый ИИ', (t) async {
    await open(
      t,
      const DialogueScreen(language: StudyLanguage.en, level: SkillLevel.medium, chapter: 0, accessory: 0),
    );
    await press(t, 'Подключить ИИ');
    await press(t, 'Начать диалог');
    await press(t, 'Новый разговор');
    expect(find.byTooltip('Отправить'), findsOneWidget);
    await press(t, 'Отключить ИИ');
    expect(find.byTooltip('Сверить с примером'), findsOneWidget);
  });
  testWidgets('Пауза и отмена сброса сохраняют ход морского боя', (t) async {
    await open(t, const BattleshipScreen());
    await press(t, 'Готово');
    expect(find.text('Передай телефон'), findsOneWidget);
    await t.tap(find.byTooltip('Пауза'));
    await t.pumpAndSettle();
    await press(t, 'Продолжить');
    await t.tap(find.byTooltip('Заново'));
    await t.pumpAndSettle();
    await press(t, 'Отмена');
    expect(find.text('Передай телефон'), findsOneWidget);
    await t.tap(find.byTooltip('Заново'));
    await t.pumpAndSettle();
    await press(t, 'Начать заново');
    expect(find.text('Готово'), findsOneWidget);
  });
  for (final hasRecord in [false, true]) {
    testWidgets('Все 26 карточек на узком телефоне, рекорды = $hasRecord', (t) async {
      if (hasRecord) {
        for (final name in ['reflex', 'hoops', 'snake', '2048', 'ricochet_0']) {
          BestScore.submit(name, 124);
        }
      }
      await open(t, const GamesScreen(), width: 360);
      final covers = <Cover>{};
      for (int i = 0; i < 16; i++) {
        covers.addAll(t.widgetList<GameArtwork>(find.byType(GameArtwork)).map((art) => art.cover));
        expect(t.takeException(), isNull);
        if (covers.length == 26) break;
        await t.drag(find.byType(CustomScrollView), const Offset(0, -385));
        await t.pumpAndSettle();
      }
      expect(covers, containsAll(Cover.values));
    });
  }
  testWidgets('Рекорд и число игроков остаются у коротких игр', (t) async {
    BestScore.submit('reflex', 254, lowerIsBetter: true);
    await open(t, const GamesScreen(), width: 1200);
    await press(t, 'Быстро вдвоём');
    expect(find.text('Рекорд 254 мс'), findsOneWidget);
    expect(find.text('2–4 игрока'), findsWidgets);
    expect(find.text('Морской бой'), findsNothing);
    await press(t, 'Крестики-нолики');
    await t.pageBack();
    await t.pumpAndSettle();
    await press(t, 'Все');
    expect(find.text('Недавно играли'), findsOneWidget);
  });
}
