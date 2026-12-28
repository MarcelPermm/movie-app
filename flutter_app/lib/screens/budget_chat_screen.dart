import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../core/chat_gateway.dart';
import '../data/budget_analysis.dart';
import '../data/budget_chat.dart';
import '../data/budget_plan.dart';
import '../data/budget_plan_chat.dart';
import '../theme.dart';
import '../widgets/common.dart' show formatCents, formatMoney;
import '../widgets/planner.dart';

class BudgetChatScreen extends StatefulWidget {
  const BudgetChatScreen({
    super.key,
    required BudgetScenario this.scenario,
    this.transport = http.Client.new,
    this.question = '',
  }) : plan = null;
  const BudgetChatScreen.planning({super.key, required PlanDraft this.plan, this.transport = http.Client.new})
    : scenario = null,
      question = '';
  final String question;
  final BudgetScenario? scenario;
  final PlanDraft? plan;
  final ChatTransport transport;
  @override
  State<BudgetChatScreen> createState() => _BudgetChatScreenState();
}

class _BudgetChatScreenState extends State<BudgetChatScreen> {
  late final BudgetConversation chat = widget.plan == null
      ? BudgetChat(widget.scenario!, transport: widget.transport)
      : PlanChat(widget.plan!, transport: widget.transport);
  late final input = TextEditingController(text: widget.question);
  final scroll = ScrollController();
  final focus = FocusNode();
  bool consent = false, sending = false;
  String? error, pending;

  @override
  void dispose() {
    chat.close();
    input.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _policy() async {
    try {
      if (await launchUrl(Uri.parse(ChatService.vireonix.privacy), mode: LaunchMode.externalApplication)) {
        return;
      }
    } on Object {
      /* Show the policy address if the OS cannot open it. */
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: SelectableText(ChatService.vireonix.privacy)));
    }
  }

  Future<bool> _ask(String question) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Что увидит Vireonix'),
            scrollable: true,
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(chat.preview, style: const TextStyle(height: 1.45)),
                  const Divider(height: 24),
                  const Text('Ваш вопрос'),
                  Text(question, style: TextStyle(color: AppColors.gold)),
                  const SizedBox(height: 14),
                  const Text(
                    'С каждым вопросом сервис получит эту сводку и до трёх предыдущих пар сообщений. Точные суммы, названия из бюджета и выписка автоматически не передаются.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Vireonix может сохранять переписку и использовать её для обучения. Не пишите личные данные, суммы и реквизиты. Разрешение действует до выхода из чата.',
                  ),
                  TextButton(onPressed: _policy, child: const Text('Как сервис обрабатывает данные')),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Разрешить и отправить'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _end() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
  });

  Future<void> _send([String? suggestion]) async {
    if (sending) return;
    final question = (suggestion ?? input.text).trim();
    final validation = BudgetChat.validate(question);
    if (validation != null) {
      setState(() => error = validation);
      return;
    }
    if (!consent) {
      final ok = await _ask(question);
      if (!ok || !mounted) return;
      consent = true;
    }
    setState(() {
      sending = true;
      pending = question;
      error = null;
      input.clear();
    });
    _end();
    try {
      await chat.send(question);
    } on ChatFailure catch (e) {
      error = e.message;
    } on Object {
      error = 'Не удалось получить ответ. Проверьте подключение и повторите.';
    } finally {
      if (mounted) {
        setState(() {
          pending = null;
          sending = false;
          if (error != null) input.text = question;
        });
        _end();
        focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scenario;
    final plan = widget.plan;
    final turns = chat.turns;
    final compact = MediaQuery.sizeOf(context).width < 500;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: Text(plan == null ? 'Обсудить бюджет' : 'План с ИИ')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scroll,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (plan != null)
                            PlannerPanel(
                              accent: AppColors.gold,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Черновик на следующий месяц', style: AppText.display(19)),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Лимиты и поездки — ${formatMoney(plan.total)}. Отложить — ${formatMoney(plan.savings)}.',
                                  ),
                                  Text('Остаток — ${formatMoney(plan.remaining)}.'),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Суммы рассчитаны на устройстве. ИИ предложит варианты, их можно перенести в черновик.',
                                    style: TextStyle(color: AppColors.textDim),
                                  ),
                                ],
                              ),
                            ),
                          if (s != null)
                            PlannerPanel(
                              accent: AppColors.gold,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.analysis.period, style: TextStyle(color: AppColors.gold)),
                                  const SizedBox(height: 8),
                                  Text(
                                    s.analysis.insight,
                                    style: const TextStyle(fontSize: 16, height: 1.45),
                                  ),
                                  if (s.saving > 0)
                                    Text(
                                      'В выбранном сценарии можно сэкономить ${formatCents(s.saving)}.',
                                      style: const TextStyle(height: 1.45),
                                    ),
                                  if (s.after != null)
                                    Text('Остаток в этом сценарии — ${formatCents(s.after!)}.'),
                                  if (s.analysis.coverage.isNotEmpty)
                                    Text(s.analysis.coverage, style: TextStyle(color: AppColors.textDim)),
                                ],
                              ),
                            ),
                          if (turns.isEmpty && !sending) ...[
                            const SizedBox(height: 20),
                            Text('С чего начнём?', style: AppText.display(22, height: 1.3)),
                            const SizedBox(height: 8),
                            for (final q
                                in s == null
                                    ? [
                                        'Предложи лимиты на следующий месяц. Где разумнее сэкономить?',
                                        'Хочу больше откладывать. Предложи более экономный вариант.',
                                        'Хочу сохранить встречи с друзьями. Что ещё можно изменить?',
                                      ]
                                    : [
                                        if (s.analysis.quarter && s.analysis.months.last.total > 0)
                                          'Чем последний месяц отличается от всех трёх?',
                                        'Где можно сэкономить без жёстких ограничений?',
                                        'Как распределить остаток и начать откладывать?',
                                        'Предложи план на неделю с учётом моих трат.',
                                      ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: OutlinedButton(
                                  onPressed: () => _send(q),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    child: Text(q, textAlign: TextAlign.center),
                                  ),
                                ),
                              ),
                          ],
                          for (final t in turns) ...[
                            _message(t.question, user: true),
                            _message(chat.display(t.answer)),
                          ],
                          if (chat is PlanChat && turns.isNotEmpty && !sending) _proposal(chat as PlanChat),
                          if (pending != null) _message(pending!, user: true),
                          if (sending)
                            const Padding(padding: EdgeInsets.all(18), child: LinearProgressIndicator()),
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(error!, style: TextStyle(color: AppColors.red)),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 10),
                    child: Text(
                      consent
                          ? 'Vireonix  ·  ИИ может ошибаться. Сверяйте суммы с расчётом.'
                          : 'Чат с Vireonix  ·  До подтверждения данные остаются в приложении.',
                      style: TextStyle(fontSize: 12, color: AppColors.textDim),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          focusNode: focus,
                          controller: input,
                          enabled: !sending,
                          maxLines: 3,
                          minLines: 1,
                          maxLength: 900,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(hintText: 'Спросить о бюджете', counterText: ''),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Отправить',
                        onPressed: sending ? null : () => _send(),
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _proposal(PlanChat coach) {
    final d = coach.draft;
    final changes = d.plan.categories.where((c) => coach.original.caps[c.id] != d.caps[c.id]).toList();
    if (changes.isEmpty) {
      return const Padding(padding: EdgeInsets.only(top: 14), child: Text('Лимиты остались прежними.'));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: PlannerPanel(
        accent: AppColors.green,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Предложение ИИ', style: AppText.display(19)),
            const SizedBox(height: 10),
            for (final c in changes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(c.name),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          formatMoney(coach.original.caps[c.id]!),
                          style: TextStyle(color: AppColors.textDim),
                        ),
                        Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.textDim),
                        Text(formatMoney(d.caps[c.id]!), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ],
                ),
              ),
            Text(
              'Остаток после накоплений — ${formatMoney(d.remaining)}',
              style: TextStyle(color: d.remaining < 0 ? AppColors.red : AppColors.green),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.onGold,
              ),
              onPressed: () => Navigator.pop(context, d),
              child: const Text('Перенести в черновик'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String text, {bool user = false}) => Align(
    alignment: user ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 580),
      padding: const EdgeInsets.all(16),
      margin: EdgeInsets.only(top: 14, left: user ? 32 : 0, right: user ? 0 : 20),
      decoration: BoxDecoration(
        color: user ? AppColors.goldWash(.14) : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: SelectableText(text, style: const TextStyle(fontSize: 16, height: 1.47)),
    ),
  );
}
