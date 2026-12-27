import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/games/air_hockey.dart';
import 'package:movie_app/games/game_artwork.dart';
import 'package:movie_app/games/games_screen.dart';
import 'package:movie_app/games/puzzle_games.dart';
import 'package:movie_app/games/puzzle_logic.dart';
import 'package:movie_app/games/reaction_game.dart';
import 'package:movie_app/games/words_game.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('GAMES_PREVIEW');
  const marker = ValueKey('games-preview');
  const library = Scaffold(backgroundColor: Colors.transparent, body: GamesScreen());
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    if (!preview) return;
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
    AppTheme.notifier.value = AppThemeId.glass;
  });

  Future<void> render(WidgetTester t, Widget screen, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: (context, child) => RepaintBoundary(
          key: marker,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(size.width < 350 ? 1.2 : 1)),
            child: Stack(fit: StackFit.expand, children: [const AppBackdrop(), child!]),
          ),
        ),
        home: screen,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> snap(WidgetTester t, String tag) async {
    if (!preview) return;
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(marker));
    await t.runAsync(() async {
      final image = await box.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/games-$tag.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final w in [320, 360, 650, 1200]) {
    testWidgets('Каталог, фильтры и игра с ботом на $w', (t) async {
      await render(t, library, Size(w.toDouble(), w > 600 ? 850 : 740));
      await snap(t, 'hub-$w');
      await t.tap(find.text('С ботом'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      expect(t.widget<AirHockeyScreen>(find.byType(AirHockeyScreen)).vsBot, isTrue);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Одному'));
      await t.pumpAndSettle();
      await t.tap(find.text('Одному'));
      await t.pumpAndSettle();
      expect(find.text('С ботом'), findsNothing);
      expect(find.text('Аэрохоккей'), findsOneWidget);
      expect(find.text('Морской бой'), findsNothing);
      await t.tap(find.text('Вдвоём'));
      await t.pumpAndSettle();
      expect(find.text('Аэрохоккей'), findsOneWidget);
    });
  }
  testWidgets('Все девять новинок доступны из отдельной подборки', (t) async {
    await render(t, library, const Size(1200, 820));
    await t.tap(find.text('Новинки'));
    await t.pumpAndSettle();
    await snap(t, 'new');
    expect(find.byType(GameArtwork), findsNWidgets(9));
    expect(find.text('Аэрохоккей'), findsNothing);
    await t.tap(find.text('Найди пару'));
    await t.pumpAndSettle();
    await t.tap(find.text('2'));
    await t.pumpAndSettle();
    expect(t.widget<PairsScreen>(find.byType(PairsScreen)).players, 2);
  });
  testWidgets('У каждой новинки свой маршрут, выход возвращает к подборке', (t) async {
    AppTheme.notifier.value = AppThemeId.paper;
    await render(t, library, const Size(1290, 855));
    await t.tap(find.text('Новинки'));
    await t.pumpAndSettle();
    await snap(t, 'paper');
    for (final name in [
      'Рикошет',
      'Дуэль на орбите',
      'Шпион',
      'Баскетбол',
      'Слово дня',
      'Лунная посадка',
      'Контакт',
      'Найди пару',
      'Кто я?',
    ]) {
      await t.tap(find.text(name));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      if (name == 'Баскетбол' || name == 'Найди пару') {
        await t.tap(find.text('1'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
      }
      expect(find.byType(GamesScreen), findsNothing, reason: name);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.byType(GameArtwork), findsNWidgets(9), reason: name);
    }
    await t.tap(find.text('Вдвоём'));
    await t.pumpAndSettle();
    await t.tap(find.text('Кто я?'));
    await t.pumpAndSettle();
    expect(find.text('Игроков · 2'), findsOneWidget);
  });
  testWidgets('Избранное сохраняется и ограничивает случайный выбор', (t) async {
    const size = Size(1150, 820);
    await render(t, library, size);
    await t.tap(find.byTooltip('В избранное · Аэрохоккей'));
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await render(t, library, size);
    await t.tap(find.text('Избранное'));
    await t.pumpAndSettle();
    expect(find.text('Аэрохоккей'), findsOneWidget);
    expect(find.text('Боулинг'), findsNothing);
    await t.tap(find.text('Случайная игра'));
    await t.pumpAndSettle();
    expect(find.text('С кем сыграть?'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Убрать из избранного · Аэрохоккей'));
    await t.pumpAndSettle();
    expect(find.text('Аэрохоккей'), findsNothing);
    expect(find.text('Все игры'), findsOneWidget);
  });

  test('400 сетей решаются, подсказка и отмена возвращают ожидаемое состояние', () {
    for (int n = 3; n <= 6; n++) {
      for (int seed = 0; seed < 100; seed++) {
        final b = Circuit(n, seed);
        expect(b.won, isFalse);
        final start = [...b.pieces];
        b.turn(0);
        b.undo();
        expect(b.pieces, start);
        for (int i = 0; i < n * n && !b.won; i++) {
          expect(b.hint(), greaterThanOrEqualTo(0));
        }
        expect(b.won, isTrue);
        expect(b.live.length, n * n);
        expect(b.hint(), -1);
      }
    }
  });
  test('В парах нельзя дважды открыть карту, после ошибки ход переходит', () {
    final b = PairDeck(2, [0, 1, 2, 3]);
    expect(b.flip(0), isTrue);
    expect(b.flip(0), isFalse);
    b.flip(b.cards.indexWhere((s) => s != b.cards.first));
    expect(b.flip(5), isFalse);
    b.resolve();
    expect(b.active, 1);
    for (final s in [0, 1, 2, 3]) {
      b.flip(b.cards.indexOf(s));
      b.flip(b.cards.lastIndexOf(s));
      b.resolve();
      expect(b.flip(b.cards.indexOf(s)), isFalse);
      expect(b.active, 1);
    }
    expect(b.attempts, 5);
    expect(b.scores, [0, 4]);
    expect(b.won, isTrue);
  });
  for (final size in const [Size(320, 560), Size(650, 320), Size(1000, 720)]) {
    testWidgets('Контакт и пары на $size', (t) async {
      await render(t, const CircuitScreen(), size);
      await t.tap(find.text('Подсказка'));
      await t.pumpAndSettle();
      expect(find.textContaining('Ходов 1'), findsOneWidget);
      await snap(t, 'circuit-${size.width.toInt()}');
      await t.tap(find.byTooltip('Отменить ход'));
      await t.pumpAndSettle();
      expect(find.textContaining('Ходов 0'), findsOneWidget);
      await render(t, const PairsScreen(players: 2), size);
      await t.tap(find.text('15 пар'));
      await t.pumpAndSettle();
      await t.tap(find.text('29'));
      await t.pumpAndSettle();
      await t.tap(find.text('30'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 325));
      expect(find.byType(GameArtwork), findsNWidgets(2));
      await snap(t, 'pairs-${size.width.toInt()}');
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
    });
  }
  testWidgets('Реакция отличает фальстарт и первый верный ответ', (t) async {
    await render(t, const ReactionScreen(players: 4), const Size(960, 680));
    await snap(t, 'reaction');
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.pump();
    expect(find.textContaining('фальстарт'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 5));
    expect(find.text('ЖМИ!'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    await t.pump();
    expect(find.textContaining('Зелёный ·'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Слова, клавиши, пауза, исправление и передача хода', (t) async {
    await render(t, const WordsScreen(teams: 3), const Size(390, 760));
    await snap(t, 'words');
    await t.tap(find.text('30 с'));
    await t.pumpAndSettle();
    await t.tap(find.text('Начать · 30 с'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('+1'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    await t.pump(const Duration(seconds: 39));
    expect(find.text('Продолжить'), findsOneWidget);
    await t.tap(find.text('Продолжить'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.text('+0'), findsOneWidget);
    await snap(t, 'word-card');
    await t.pump(const Duration(seconds: 29));
    await t.pumpAndSettle();
    await t.tap(find.text('−1'));
    await t.pumpAndSettle();
    expect(find.textContaining('Красные  +2'), findsOneWidget);
    await t.tap(find.text('Завершить ход'));
    await t.pumpAndSettle();
    expect(find.textContaining('Синие · раунд 1'), findsOneWidget);
  });

  testWidgets('Все обложки рисуются на узких карточках', (t) async {
    await render(
      t,
      GridView.count(
        crossAxisCount: 4,
        childAspectRatio: 1.8,
        children: [for (final cover in Cover.values) GameArtwork(cover)],
      ),
      const Size(1008, 980),
    );
    expect(find.byType(GameArtwork), findsNWidgets(Cover.values.length));
    await snap(t, 'art');
  });
}
