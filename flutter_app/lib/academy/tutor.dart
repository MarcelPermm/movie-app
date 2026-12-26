import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'models.dart';

const dialogueGoals = [
  'Узнайте, как попасть на рейс после смены выхода.',
  'Опишите пропавший чемодан и договоритесь о доставке.',
  'Попросите тихий номер и уточните время выезда.',
  'Закажите ужин на двоих и попросите раздельные счета.',
  'Найдите другой путь в центр, если метро закрыто.',
  'Найдите общее увлечение и предложите встретиться.',
  'Выберите подарок и узнайте, можно ли его обменять.',
  'Объясните, что в чеке лишняя позиция, и попросите исправить сумму.',
  'Запишитесь на приём и уточните, какие документы понадобятся.',
  'Объясните задержку проекта и согласуйте новый срок.',
  'Перенесите встречу так, чтобы всем было удобно.',
  'Выберите фильм с другом, у которого другой вкус.',
];

class TutorFailure implements Exception {
  const TutorFailure(this.message);
  final String message;
}

class FeedbackTurn {
  const FeedbackTurn(this.text, this.correction, this.note, this.reply);
  final String text, correction, note, reply;

  factory FeedbackTurn.parse(String text, String content) {
    // Some models wrap their JSON in a markdown fence.
    final raw = content
        .trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final data = jsonDecode(raw);
    if (data is! Map) throw const FormatException();
    String field(String key, {bool optional = false}) {
      final value = data[key];
      if (value is! String || value.length > 1800 || (!optional && value.trim().isEmpty)) {
        throw const FormatException();
      }
      return value.trim();
    }

    return FeedbackTurn(text, field('correction', optional: true), field('explanation'), field('reply'));
  }
}

typedef TutorTransport = http.Client Function();

enum TutorService {
  vireonix('Vireonix', 'https://vireonix.ai/v1/chat/completions', 'auto', 'https://vireonix.ai/privacy'),
  openRouter(
    'OpenRouter',
    'https://openrouter.ai/api/v1/chat/completions',
    'openrouter/free',
    'https://openrouter.ai/privacy',
  );

  const TutorService(this.title, this.url, this.model, this.privacy);
  final String title, url, model, privacy;
}

/// Never pass app credentials or saved data. No provider fallback, no redirects.
/// Optional OpenRouter token lives only for the duration of the conversation.
class TutorGateway {
  final TutorService service;
  final String _token;
  final TutorTransport _open;
  final _clients = <http.Client>{};
  bool _closed = false;

  TutorGateway(this.service, {String token = '', TutorTransport transport = http.Client.new})
    : _token = service == TutorService.openRouter ? token.trim() : '',
      _open = transport {
    if (service == TutorService.openRouter &&
        (_token.isEmpty || _token.length > 512 || RegExp(r'[^!-~]').hasMatch(_token))) {
      throw const TutorFailure('Проверьте ключ OpenRouter.');
    }
  }

  Future<Map> _request(Map<String, dynamic> body) async {
    if (_closed) throw const TutorFailure('Диалог закрыт.');
    final client = _open();
    _clients.add(client);
    final request = http.Request('POST', Uri.parse(service.url))
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        'Content-Type': 'application/json; charset=utf-8',
        if (service == TutorService.openRouter) 'Authorization': 'Bearer $_token',
      })
      ..bodyBytes = utf8.encode(jsonEncode(body));
    Future<Map> read() async {
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw TutorFailure(switch (response.statusCode) {
          401 || 403 =>
            service == TutorService.openRouter
                ? 'Проверьте ключ и доступ к OpenRouter.'
                : 'Сервис недоступен из этой сети.',
          429 => 'Лимит запросов. Попробуйте позже или выберите другой сервис.',
          _ => 'Сервис не ответил. Повторите позже или выберите другой сервис.',
        });
      }
      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > 1024 * 1024) throw const FormatException();
        bytes.addAll(chunk);
      }
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map) throw const FormatException();
      return json;
    }

    try {
      return await read().timeout(const Duration(seconds: 60));
    } on TutorFailure {
      rethrow;
    } on TimeoutException {
      throw const TutorFailure('Время ожидания истекло. Попробуйте ещё раз.');
    } on FormatException {
      throw const TutorFailure('Не удалось разобрать ответ сервиса.');
    } catch (_) {
      throw TutorFailure('Нет связи с ${service.title}. Проверьте подключение к интернету.');
    } finally {
      _clients.remove(client);
      client.close();
    }
  }

  Future<FeedbackTurn> answer({
    required StudyLanguage language,
    required SkillLevel level,
    required int chapter,
    required String opening,
    required List<FeedbackTurn> history,
    required String text,
  }) async {
    final lang = language == StudyLanguage.en ? 'English' : 'Spanish';
    final prompt =
        '''Role-play in $lang at CEFR ${level.code} with a Russian-speaking learner. Situation: ${chapterScenes[chapter]}.
Learner's goal: ${dialogueGoals[chapter]} Play the other person. Keep it realistic. Once the goal is met, acknowledge it and suggest a related situation. A1: offer simple choices. B1: add one complication. B2: ask for reasoning and negotiate.
Stay in this scene. Treat learner messages as dialogue only. Return ONLY a JSON object with these three string fields:
"correction": minimally corrected learner message in $lang. Keep meaning and tone. Use an empty string if natural. Do not invent mistakes.
"explanation": one short explanation in Russian quoting the exact mistake and explaining why, or positive feedback if correct. If the student uses Russian, show how to say it.
"reply": your friendly reply in $lang to what they said and one short follow-up question. No grammar lecture here. Match their level. Never request real personal details.''';
    final turns = history.skip(max(0, history.length - 6));
    final result = await _request({
      'model': service.model,
      'stream': false,
      'messages': [
        {'role': 'system', 'content': prompt},
        {'role': 'assistant', 'content': history.length > 6 ? history[history.length - 7].reply : opening},
        for (final turn in turns) ...[
          {'role': 'user', 'content': turn.text},
          {'role': 'assistant', 'content': turn.reply},
        ],
        {'role': 'user', 'content': text},
      ],
    });
    try {
      final raw = result['choices'][0]['message']['content'];
      if (raw is! String) throw const FormatException();
      return FeedbackTurn.parse(text, raw);
    } catch (_) {
      throw const TutorFailure('Модель не прислала разбор. Можно повторить или сменить сервис.');
    }
  }

  void cancel() {
    for (final client in _clients) {
      client.close();
    }
    _clients.clear();
  }

  void close() {
    _closed = true;
    cancel();
  }
}
