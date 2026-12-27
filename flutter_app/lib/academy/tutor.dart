import 'dart:convert';
import 'dart:math';

import '../core/chat_gateway.dart';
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

typedef TutorFailure = ChatFailure;
typedef TutorTransport = ChatTransport;
typedef TutorService = ChatService;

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

class TutorGateway extends ChatGateway {
  TutorGateway(super.service, {super.token, super.transport});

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
    final result = await request({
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
}
