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
    expect(chat, hasLength(15));
    expect(chat.first['content'], contains('Spanish'));
    expect(chat.first['content'], contains('A1–A2'));
    expect(chat.first['content'], contains(chapterScenes[3]));
    expect(chat[1]['content'], 'reply3');
    expect(chat.last['content'], '¡Hola!');
    expect(post.body, isNot(contains('word3')));
    expect(post.body, isNot(contains('not-for-this-provider')));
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
      t.view.viewInsets = const FakeViewPadding(bottom: 184);
      t.view.physicalSize = const Size(800, 370);
      await t.pumpAndSettle();
      expect(t.getBottomRight(input).dy, lessThanOrEqualTo(186));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
