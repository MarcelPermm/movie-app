import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import '../core/chat_gateway.dart';
import 'budget_chat.dart';
import 'budget_plan.dart';

/// The model can only suggest percentages for known flexible groups.
/// It has no access to the repository, user settings, or the save action.
class PlanChat implements BudgetConversation {
  PlanChat(this.original, {ChatTransport transport = http.Client.new})
    : _gateway = ChatGateway(ChatService.vireonix, transport: transport),
      draft = original;
  final ChatGateway _gateway;
  final PlanDraft original;
  PlanDraft draft;
  final _turns = <BudgetTurn>[];
  @override
  List<BudgetTurn> get turns => List.unmodifiable(_turns);
  @override
  String get preview => original.preview;
  @override
  String display(String answer) => (jsonDecode(answer) as Map)['reply'] as String;
  @override
  void close() => _gateway.close();

  @override
  Future<void> send(String question) async {
    final error = BudgetChat.validate(question);
    if (error != null) throw ChatFailure(error);
    final allowed = {for (final row in original.movable) row.group.name: row.group};
    final prompt =
        '''Ты помогаешь составить реалистичный план расходов на следующий месяц. Отвечай по-русски дружелюбно и по делу.
Сводка пользователя. $preview
Это исходный черновик, все группы в нём уже учтены. Числа в сводке округлены. Не считай остаток и не суди о достаточности резерва. В reply не пиши чисел, долей или процентов, даже словами. Все расчёты и итоговую таблицу вариантов покажет приложение. Не дави и не запрашивай подтверждения в чате.
Учитывай приоритеты, предложи конкретное изменение лимитов, объясни компромисс и задай один короткий вопрос. Не давай инвестиционных или кредитных советов. Не запрашивай суммы или личные данные. Не предлагай урезать обязательные платежи. Изменить можно только перечисленные гибкие группы. Если дохода не хватает, скажи об этом. Лимиты не применяются без подтверждения.
Верни строго один JSON-объект с полями "reply" (русский текст до 90 слов без разметки, без денежных сумм) и "factors" (объект с целыми процентами от исходного ориентира). Допустимые ключи factors — ${allowed.isEmpty ? 'нет, верни {}' : allowed.keys.join(', ')}. 100 означает сохранить ориентир, 90 означает сократить на 10 процентов. Диапазон 0–130. Меняй только уместные группы. Неизменённые можно пропускать. Лимиты дополнительно ограничены доступным доходом. Не утверждай, что суммы уже сохранены.''';
    final data = await _gateway.request({
      'model': _gateway.service.model,
      'stream': false,
      'messages': [
        {'role': 'system', 'content': prompt},
        for (final t in _turns.skip(max(0, _turns.length - 3))) ...[
          {'role': 'user', 'content': t.question},
          {'role': 'assistant', 'content': t.answer},
        ],
        {'role': 'user', 'content': question},
      ],
    });
    try {
      final raw = (data['choices'][0]['message']['content'] as String)
          .trim()
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '');
      final result = jsonDecode(raw) as Map;
      var reply = (result['reply'] as String).trim();
      if (reply.isEmpty || reply.length > 2000) throw const FormatException();
      final factors = result['factors'] as Map;
      final next = {...draft.factors};
      for (final e in factors.entries) {
        final g = allowed[e.key], value = e.value;
        if (g == null || value is! int || value < 0 || value > 130) throw const FormatException();
        next[g] = value;
      }
      final updated = original.adjust(next);
      if (RegExp(r'\d|%|₽|процент|рубл', caseSensitive: false).hasMatch(reply)) {
        final changed = original.movable
            .where((c) => updated.caps[c.id] != original.caps[c.id])
            .map((c) => c.group.title)
            .toSet();
        reply = changed.isEmpty
            ? 'Лимиты пока без изменений. Что важно сохранить в следующем месяце?'
            : 'Предлагаю пересмотреть ${changed.map((s) => '«$s»').join(', ')}. Какие расходы вы хотите оставить без изменений?';
      }
      _turns.add((question: question, answer: jsonEncode({'reply': reply, 'factors': factors})));
      draft = updated;
    } on Object {
      throw const ChatFailure('ИИ прислал некорректные лимиты. Черновик не изменился. Попробуйте ещё раз.');
    }
  }
}
