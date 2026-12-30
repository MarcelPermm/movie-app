import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/tutor.dart';
import 'package:movie_app/adventures/adventure.dart';
import 'package:movie_app/adventures/call.dart';
import 'package:movie_app/adventures/call_story.dart';
import 'package:movie_app/adventures/story_store.dart';
import 'package:movie_app/theme.dart';

import 'adventure_voices_harness.dart';

http.Response chat(String text) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'choices': [
        {
          'message': {'content': text},
        },
      ],
    }),
  ),
  200,
);

void main() {
  prepareAdventure();

  test('Время можно переспросить, автобус не раскрывает вход. Правки и перемотка сохраняют вопросы', () {
    final story = CallStory()..ask(Say.walk);
    expect(story.asked, {Say.walk});
    for (int i = 0; i < 3; i++) {
      story.say(Say.repeat);
    }
    expect(story.asked, {Say.walk, Say.repeat, Say.times});
    story
      ..phase = CallPhase.plan
      ..say(Say.early)
      ..confirm()
      ..confirm();
    final restored = CallStory.restore(story.snapshot());
    expect(restored.phase, CallPhase.ringing);
    restored
      ..phase = CallPhase.sam
      ..say(Say.fix)
      ..say(Say.talk)
      ..confirm()
      ..phase = CallPhase.sam
      ..say(Say.skip);
    expect(restored.asked, story.asked);
    expect(restored.booking, Booking.stars);
    expect(restored.phase, CallPhase.sam);
    restored.say(Say.meet);
    expect(restored.phase, CallPhase.ending);
    expect(CallStory.restore({'phase': 'review', 'booking': 'unknown'}).phase, CallPhase.waiting);
  });

  test('Оба запроса передают только фразу и авторскую сцену на выбранном уровне', () async {
    final calls = <http.Request>[];
    final gateway = TutorGateway(
      TutorService.vireonix,
      transport: () => MockClient((request) async {
        calls.add(request);
        return calls.length == 1
            ? chat('Vamos.')
            : chat('{"correction":"Mi amigo llega.","explanation":"Нужна форма llega."}');
      }),
    );
    addTearDown(gateway.close);
    final result = await gateway.checkPhrase(
      language: StudyLanguage.es,
      level: SkillLevel.basic,
      scene: 'Планетарий',
      goal: 'Билет на завтра',
      opening: '¿Un billete?',
      text: 'Mi amigo llegar.',
    );
    expect(result.correction, 'Mi amigo llega.');
    expect(calls, hasLength(2));
    for (final request in calls) {
      final messages = jsonDecode(utf8.decode(request.bodyBytes))['messages'] as List;
      expect(messages, hasLength(2));
      for (final fact in ['Spanish', 'A1–A2', 'Планетарий', 'Билет на завтра', '¿Un billete?']) {
        expect(messages.first['content'], contains(fact));
      }
      expect(messages.last, {'role': 'user', 'content': 'Mi amigo llegar.'});
    }
  });

  for (final language in StudyLanguage.values) {
    for (final (index, booking) in Booking.values.indexed) {
      final wide = language == StudyLanguage.en;
      String say(Say option) => option.line.inLanguage(language);
      testWidgets('Звонок ${language.name}, ${booking.title}, ${wide ? 1440 : 320}px', (t) async {
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('monkey/academy/speech'),
          (_) async => false,
        );
        final theme = AppThemeId.values[index];
        await openAdventure(t, const CallScreen(), wide: wide, theme: theme);
        if (!wide) await press(t, 'Испанский · A1–A2');
        await preview(t, 'call-${language.name}');
        await press(t, 'Ответить с озвучкой');
        expect(find.textContaining('Голос недоступен'), findsOneWidget);
        await preview(t, 'lina-${language.name}');
        await press(t, 'Перевод');
        await press(t, say(Say.walk));
        await press(t, say(Say.times));
        for (int i = 0; i < 3; i++) {
          await press(t, say(Say.repeat));
        }
        await press(t, 'По частям');
        await press(t, 'Собрать план');
        await preview(t, 'plan-${language.name}');
        await press(t, say(bookings.keys.elementAt(index)));
        await press(t, 'Подтвердить');
        await t.pumpWidget(const SizedBox.shrink());
        await openAdventure(t, const CallScreen(), wide: wide, theme: theme);
        expect(find.text('Сэм звонит тебе'), findsOneWidget);
        expect(find.text('Ответить с озвучкой'), findsOneWidget);
        await press(t, 'Прочитать');
        if (booking == Booking.stars) {
          await press(t, say(Say.oldDoor));
          await press(t, 'Попробовать ещё');
          await press(t, say(Say.late));
          await press(t, 'Уточнить у Лины');
          await press(t, 'Ответить Сэму');
        }
        await press(t, say([Say.alone, Say.stay, Say.meet, Say.next][index]));
        expect(find.text(booking.title), findsOneWidget);
        await preview(t, '${booking.name}-${language.name}');
        if (booking == Booking.stars) {
          await press(t, 'За стойкой планетария');
          await press(t, say(Say.offerEarly));
          await press(t, say(Say.offerLate));
          await press(t, say(Say.dome));
          await press(t, say(Say.blue));
          expect(find.text('Первая смена удалась'), findsOneWidget);
        }
        await t.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('Тихий звонок, уточнение и смена роли не включают звук', (t) async {
    final spoken = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('monkey/academy/speech'),
      (message) async {
        if (message.method == 'speak') spoken.add(message);
        return true;
      },
    );
    await openAdventure(t, const CallScreen());
    await press(t, 'Прочитать');
    await press(t, 'По частям');
    await press(t, Say.times.line.en);
    await press(t, 'Собрать план');
    await press(t, 'Пешком');
    await press(t, 'Собрать план');
    await press(t, Say.stars.line.en);
    await press(t, 'Подтвердить');
    expect(find.text('Ответить с озвучкой'), findsOneWidget);
    await press(t, 'Прочитать');
    await press(t, 'Уточнить у Лины');
    await press(t, 'Ответить Сэму');
    await press(t, Say.meet.line.en);
    await press(t, 'За стойкой планетария');
    await press(t, Say.offerLate.line.en);
    expect(spoken, isEmpty);
    await press(t, 'Включить озвучку');
    expect(spoken, hasLength(1));
    await press(t, Say.blue.line.en);
    await press(t, 'Ещё одна смена');
    await press(t, Say.offerEarly.line.en);
    expect(spoken, hasLength(1));
    await press(t, 'Включить озвучку');
    await press(t, 'Отключить озвучку');
    await press(t, Say.offerLate.line.en);
    expect(spoken, hasLength(2));
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final networkError in [false, true]) {
    testWidgets('Озвучка и пример при ${networkError ? "отказе сервиса" : "пустом разборе"}', (t) async {
      final voice = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('monkey/academy/speech'),
        (message) async {
          voice.add(message);
          return true;
        },
      );
      final requests = <http.Request>[];
      await openAdventure(
        t,
        CallScreen(
          transport: () => MockClient((request) async {
            requests.add(request);
            return networkError ? http.Response('', 429) : chat('No correction.');
          }),
        ),
        wide: true,
      );
      await press(t, 'Ответить с озвучкой');
      await press(t, 'Скажу по-своему');
      await t.enterText(find.byKey(const Key('call-input')), 'What time can we go?');
      await t.pumpAndSettle();
      await press(t, 'Проверить фразу с ИИ');
      await press(t, 'Выбрать сервис');
      await press(t, 'Отправить фразу');
      expect(requests, hasLength(networkError ? 1 : 2));
      expect(find.textContaining(networkError ? 'Лимит запросов' : 'Разбор не получен'), findsOneWidget);
      await press(t, 'Произнести пример');
      expect(voice.last.arguments, ['en', 'What time can we go?']);
      await press(t, 'Подтвердить смысл');
      expect(voice.last.method, 'speak');
      expect((voice.last.arguments as List).last, contains('seven fifteen or seven fifty'));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(voice.last.method, 'stop');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final cancel in [false, true]) {
    testWidgets('Свой ответ, клавиатура, согласие, ${cancel ? "отмена" : "неверное время от ИИ"}', (t) async {
      final calls = <http.Request>[];
      final pending = Completer<http.Response>();
      await openAdventure(
        t,
        CallScreen(
          transport: () => MockClient((request) {
            calls.add(request);
            return pending.future;
          }),
        ),
      );
      await press(t, 'Прочитать');
      await press(t, 'Скажу по-своему');
      const draft = 'What time are possible?';
      final input = find.byKey(const Key('call-input'));
      await t.ensureVisible(input);
      await t.enterText(input, draft);
      t.view.viewInsets = const FakeViewPadding(bottom: 340);
      await t.pumpAndSettle();
      expect(t.getBottomRight(input).dy, lessThanOrEqualTo(470));
      t.view.viewInsets = FakeViewPadding.zero;
      await t.pumpAndSettle();
      await press(t, 'Сравнить с примером');
      await press(t, 'Проверить фразу с ИИ');
      await press(t, 'Выбрать сервис');
      expect(calls, isEmpty);
      await press(t, 'Остаться без ИИ');
      await press(t, 'Проверить фразу с ИИ');
      expect(calls, isEmpty);
      await press(t, 'Отправить фразу', settle: false);
      await t.pump(const Duration(milliseconds: 500));
      expect(calls, hasLength(1));
      expect((jsonDecode(utf8.decode(calls.first.bodyBytes))['messages'] as List).last['content'], draft);
      if (cancel) {
        final target = find.text('Отменить запрос');
        await t.ensureVisible(target);
        await t.pump(const Duration(milliseconds: 500));
        await t.tap(target);
      }
      pending.complete(
        chat(
          '{"correction":"What times are possible?", "explanation":"Нужно множественное число.", "reply":"Come at 22:00."}',
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Нужно множественное число.'), cancel ? findsNothing : findsOneWidget);
      expect(find.textContaining('22:00'), findsNothing);
      if (cancel) await press(t, 'Сравнить с примером');
      await press(t, 'Подтвердить смысл');
      expect(find.textContaining('seven fifteen or seven fifty'), findsOneWidget);
      expect(StoryStore.read(Adventure.call).toString(), isNot(contains(draft)));
    });
  }
}
