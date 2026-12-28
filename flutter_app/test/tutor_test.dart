import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/academy/dialogue.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/tutor.dart';
import 'package:movie_app/theme.dart';

http.Response jsonResponse(Object object) => http.Response.bytes(utf8.encode(jsonEncode(object)), 200);
http.Response message(String content) => jsonResponse({
  'choices': [
    {
      'message': {'content': content},
    },
  ],
});
http.Response correction() => jsonResponse({
  'choices': [
    {
      'message': {
        'content': jsonEncode({
          'correction': 'I went home.',
          'explanation': 'У глагола go форма прошедшего времени — went.',
          'reply': 'How did you get there?',
        }),
      },
    },
  ],
});

Future<FeedbackTurn> answer(TutorGateway gateway) => gateway.answer(
  language: StudyLanguage.es,
  level: SkillLevel.basic,
  chapter: 3,
  opening: 'opening',
  history: [for (int i = 0; i < 10; i++) FeedbackTurn('word$i', 'fixed', 'reason', 'reply$i')],
  text: '¡Hola!',
);

void main() {
  test('Передаём только учебный контекст, без профиля и чужих ключей', () async {
    final sent = <http.Request>[];
    final gateway = TutorGateway(
      TutorService.vireonix,
      token: 'not-for-this-provider',
      transport: () => MockClient((req) async {
        sent.add(req);
        return correction();
      }),
    );
    addTearDown(gateway.close);
    final result = await answer(gateway);
    expect(result.correction, 'I went home.');
    final post = sent.single;
    expect(post.url.toString(), 'https://vireonix.ai/v1/chat/completions');
    expect(post.followRedirects, isFalse);
    expect(post.headers.containsKey('authorization'), isFalse);
    final data = jsonDecode(utf8.decode(post.bodyBytes));
    expect(data.keys, unorderedEquals(['messages', 'model', 'stream']));
    expect(data['model'], 'auto');
    final chat = data['messages'] as List;
    expect(chat, hasLength(14));
    expect(chat.first['content'], contains('Spanish'));
    expect(chat.first['content'], contains('A1–A2'));
    expect(chat.first['content'], contains(chapterScenes[3]));
    expect(chat.first['content'], contains('reply3'));
    expect(chat[1]['content'], 'word4');
    for (var i = 0; i < 6; i++) {
      final bot = chat[2 * i + 2];
      expect(bot['role'], 'assistant');
      expect(jsonDecode(bot['content']), {
        'correction': 'fixed',
        'explanation': 'reason',
        'reply': 'reply${i + 4}',
      });
    }
    expect(chat.last['content'], '¡Hola!');
    expect(post.body, isNot(contains('word3')));
    expect(post.body, isNot(contains('not-for-this-provider')));
  });

  test('Обычный ответ Vireonix сохраняем, для проверки отправляем только одну фразу', () async {
    final calls = <http.Request>[];
    final gateway = TutorGateway(
      TutorService.vireonix,
      transport: () => MockClient((r) async {
        calls.add(r);
        return calls.length == 1
            ? message('¡Buenos días! ¿Qué desea tomar?')
            : message('Aquí tienes\n{"correction":"","explanation":"Так можно поздороваться."}');
      }),
    );
    addTearDown(gateway.close);
    final turn = await answer(gateway);
    expect(turn.hasFeedback, isTrue);
    expect(turn.reply, '¡Buenos días! ¿Qué desea tomar?');
    expect(turn.note, 'Так можно поздороваться.');
    expect(calls, hasLength(2));
    final check = calls.last;
    expect(check.url, calls.first.url);
    expect(check.headers.containsKey('authorization'), isFalse);
    expect(check.followRedirects, isFalse);
    final messages = jsonDecode(utf8.decode(check.bodyBytes))['messages'] as List;
    expect(messages, hasLength(2));
    expect(messages.last, {'role': 'user', 'content': '¡Hola!'});
    expect(messages.toString(), isNot(contains('word9')));
    expect(messages.toString(), isNot(contains('reply9')));
  });

  test('При неполном ответе дополнительный запрос не меняет реплику собеседника', () async {
    var count = 0;
    final gateway = TutorGateway(
      TutorService.vireonix,
      transport: () =>
          MockClient((_) async => ++count == 1 ? message('{"reply":"¿Un café?"}') : correction()),
    );
    addTearDown(gateway.close);
    final result = await answer(gateway);
    expect(result.correction, 'I went home.');
    expect(result.reply, '¿Un café?');
    expect(count, 2);
  });

  test('При ошибке повторного разбора фраза остаётся непроверенной', () async {
    for (final recovery in [message('No JSON'), http.Response('', 429), jsonResponse({})]) {
      var count = 0;
      final gateway = TutorGateway(
        TutorService.vireonix,
        transport: () =>
            MockClient((_) async => ++count == 1 ? message('¿Para cuántas personas?') : recovery),
      );
      addTearDown(gateway.close);
      final result = await answer(gateway);
      expect(result.reply, '¿Para cuántas personas?');
      expect(result.hasFeedback, isFalse);
      expect(count, 2);
    }
  });

  test('Не показываем сломанный JSON и не повторяем сетевые ошибки', () async {
    for (final status in [200, 401, 429, 503]) {
      var count = 0;
      final gateway = TutorGateway(
        TutorService.vireonix,
        transport: () => MockClient((_) async {
          count++;
          return status == 200 ? message('{"correction": "bad') : http.Response('private', status);
        }),
      );
      addTearDown(gateway.close);
      await expectLater(answer(gateway), throwsA(isA<TutorFailure>()));
      expect(count, status == 200 ? 2 : 1);
    }
  });

  test('Остановка диалога исключает дополнительный запрос даже при запоздавшем ответе', () async {
    final response = Completer<http.Response>();
    var count = 0;
    final gateway = TutorGateway(
      TutorService.vireonix,
      transport: () => MockClient((_) {
        count++;
        return response.future;
      }),
    );
    addTearDown(gateway.close);
    final pending = answer(gateway);
    gateway.cancel();
    response.complete(message('¡Hola!'));
    await expectLater(pending, throwsA(isA<TutorFailure>()));
    expect(count, 1);
  });

  test('OpenRouter не получает автоматический повтор', () async {
    var count = 0;
    final gateway = TutorGateway(
      TutorService.openRouter,
      token: 'test',
      transport: () => MockClient((_) async {
        count++;
        return message('Plain text');
      }),
    );
    addTearDown(gateway.close);
    await expectLater(answer(gateway), throwsA(isA<TutorFailure>()));
    expect(count, 1);
  });

  test('Ошибки авторизации, перенаправление, лимит и сбой JSON', () async {
    expect(() => TutorGateway(TutorService.openRouter), throwsA(isA<TutorFailure>()));
    expect(() => TutorGateway(TutorService.openRouter, token: 'a\r\nb'), throwsA(isA<TutorFailure>()));
    for (final response in [
      http.Response('private', 401),
      http.Response('private', 302),
      http.Response('private', 429),
      http.Response('<html>', 200),
      jsonResponse({'data': []}),
    ]) {
      final gateway = TutorGateway(
        TutorService.vireonix,
        transport: () => MockClient((req) async => response),
      );
      await expectLater(
        answer(gateway),
        throwsA(isA<TutorFailure>().having((e) => e.message, 'error', isNot(contains('private')))),
      );
      gateway.close();
    }
    expect(() => FeedbackTurn.parse('Hello', '{}'), throwsFormatException);
    expect(
      FeedbackTurn.parse(
        '¡Hola!',
        '{"correction":"¡Hola!","explanation":"Верно","reply":"¡Hola!"}',
      ).correction,
      isEmpty,
    );
    expect(
      FeedbackTurn.parse(
        'Hola',
        '```json\n{"correction":"","explanation":"Верно","reply":"¿Y tú?"}\n```',
      ).reply,
      '¿Y tú?',
    );
  });

  for (final free in [true, false]) {
    testWidgets('Диалог ${free ? "Vireonix" : "OpenRouter"} с клавиатурой и повторной отправкой', (t) async {
      final requests = <http.Request>[];
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(370, 800);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
          home: DialogueScreen(
            language: StudyLanguage.en,
            level: SkillLevel.medium,
            chapter: 0,
            accessory: 0,
            transport: () => MockClient((req) async {
              requests.add(req);
              if (free && requests.length == 3) return message('Was it a long trip?');
              if (free && requests.length == 4) return http.Response('', 503);
              return requests.length == 1 ? jsonResponse({'invalid': true}) : correction();
            }),
          ),
        ),
      );
      Future<void> press(String text) async {
        final target = find.text(text).first;
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await press('Подключить ИИ');
      if (!free) {
        await press('OpenRouter');
        await t.enterText(find.byType(TextField).last, 'hello');
        await t.pump();
      }
      await press('Начать диалог');
      expect(requests, isEmpty);
      final input = find.byKey(const Key('dialogue-input'));
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      await t.enterText(input, 'I goed home');
      await t.pumpAndSettle();
      expect(t.getBottomRight(input).dy, lessThanOrEqualTo(480));
      await t.tap(find.byTooltip('Отправить'));
      await t.pumpAndSettle();
      expect(requests, hasLength(1));
      expect(requests.first.url.host, free ? 'vireonix.ai' : 'openrouter.ai');
      expect(requests.first.headers['authorization'], free ? isNull : 'Bearer hello');
      expect(requests.first.body, contains('I goed home'));
      expect(jsonDecode(requests.first.body)['model'], free ? 'auto' : 'openrouter/free');
      expect(t.widget<TextField>(input).controller!.text, 'I goed home');
      await press('Повторить');
      expect(requests, hasLength(2));
      expect(find.text('Как сказать лучше'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is SelectableText && w.data == 'I went home.'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is SelectableText && w.data == 'How did you get there?'),
        findsOneWidget,
      );
      expect(t.widget<TextField>(input).controller!.text, isEmpty);
      if (free) {
        await t.enterText(input, 'I took a train.');
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Отправить'));
        await t.pumpAndSettle();
        expect(requests, hasLength(4));
        expect(find.text('Без исправлений'), findsNothing);
        expect(find.textContaining('не удалось проверить'), findsOneWidget);
        expect(
          find.byWidgetPredicate((w) => w is SelectableText && w.data == 'Was it a long trip?'),
          findsOneWidget,
        );
        expect(t.widget<TextField>(input).controller!.text, isEmpty);
        await t.enterText(input, 'Not very long.');
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Отправить'));
        await t.pumpAndSettle();
        expect(requests, hasLength(5));
        expect(requests.last.body, contains('Was it a long trip?'));
        expect(find.text('Как сказать лучше'), findsNWidgets(2));
      }
      t.view.viewInsets = const FakeViewPadding(bottom: 184);
      t.view.physicalSize = const Size(800, 370);
      await t.pumpAndSettle();
      expect(t.getBottomRight(input).dy, lessThanOrEqualTo(186));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
