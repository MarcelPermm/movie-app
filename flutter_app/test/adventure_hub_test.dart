import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movie_app/adventures/adventure.dart';
import 'package:movie_app/adventures/twin_game.dart';
import 'package:movie_app/adventures/adventure_hub.dart';
import 'package:movie_app/adventures/story_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/progress_sync.dart';
import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(934);
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.glass;
  });

  test('Синхронизация сюжетов не раскрывает секреты игры и данные локальных опытов', () async {
    await Organizer.set('focus', 'Урок');
    for (final kind in Adventure.values) {
      expect(await StoryStore.save(kind, {'status': 'page', 'flag': kind.name}, owner: 934), kind != Adventure.alibi);
    }
    final public = jsonEncode(ProgressStore(934).snapshot());
    for (final kind in Adventure.values) {
      expect(public.contains('episode-${kind.name}'), !kind.onDevice && kind != Adventure.alibi);
    }
    expect(Organizer.mode, 'Урок');
    expect(StoryStore.read(Adventure.alibi), isEmpty);
    LocalStore.bind(null);
    await LocalStore.clearSession();
    LocalStore.bind(991);
    for (final kind in Adventure.values) {
      expect(StoryStore.read(kind), isEmpty);
      expect(await StoryStore.save(kind, {'status': 'other'}, owner: 934), isFalse);
      expect(await StoryStore.clear(kind, owner: 934), isFalse);
    }
    LocalStore.bind(934);
    expect(StoryStore.read(Adventure.twin)['flag'], 'twin');
    expect(StoryStore.read(Adventure.mystery)['flag'], 'mystery');
    expect(await StoryStore.clear(Adventure.twin, owner: 934), isTrue);
    expect(StoryStore.read(Adventure.twin), isEmpty);
    expect(StoryStore.read(Adventure.parallel)['flag'], 'parallel');
  });

  test('Одна сцена с двух устройств остаётся целой, разные игры объединяются', () {
    const remote = {
      'organizer': {'episode-mystery': '{"act":3,"clue":"B"}', 'episode-rpg': '{"n":1}'},
    };
    const local = {
      'organizer': {'episode-mystery': '{"act":4,"clue":"A"}', 'episode-call': '{"n":3}'},
    };
    final merged = mergeProgress(null, local, remote)['organizer'] as Map;
    expect(merged.length, 3);
    expect(merged['episode-mystery'], remote['organizer']!['episode-mystery']);
    expect(merged['episode-call'], local['organizer']!['episode-call']);
    expect(merged['episode-rpg'], remote['organizer']!['episode-rpg']);
  });

  testWidgets('Просроченный прогноз не рекламируется как готовый', (tester) async {
    final duel = TwinGame()..begin(DateTime.now().subtract(const Duration(minutes: 16)));
    await StoryStore.save(Adventure.twin, duel.snapshot(), owner: 934);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdventureHub())));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('adventure-twin')), 180);
    expect(find.text('Прогноз готов'), findsNothing);
    expect(find.text('Время вышло'), findsOneWidget);
  });

  for (final variant in AppThemeId.values) {
    testWidgets('Шесть историй на узком экране и планшете, тема ${variant.name}', (t) async {
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      AppTheme.notifier.value = variant;
      t.view.physicalSize = variant == AppThemeId.paper ? const Size(320, 640) : const Size(1056, 800);
      await t.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(variant == AppThemeId.paper ? 1.3 : 1.0)),
            child: child!,
          ),
          home: const Scaffold(body: AdventureHub()),
        ),
      );
      await t.pumpAndSettle();
      for (final kind in Adventure.values) {
        final card = find.byKey(ValueKey('adventure-${kind.name}'));
        await t.scrollUntilVisible(card, 180, scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        await t.tap(card);
        await t.pump();
        await t.pump(const Duration(milliseconds: 550));
        expect(find.byType(AppBar), findsOneWidget, reason: kind.name);
        expect(t.takeException(), isNull, reason: kind.name);
        await t.pageBack();
        await t.pump();
        await t.pump(const Duration(milliseconds: 550));
        // The list returns at the card's scroll position, with the heading offscreen.
        expect(find.byType(AdventureHub), findsOneWidget, reason: kind.name);
        expect(card, findsOneWidget, reason: kind.name);
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 4));
    });
  }
}
