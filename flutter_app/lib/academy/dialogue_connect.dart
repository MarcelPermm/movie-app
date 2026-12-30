part of 'dialogue.dart';

class _Connect extends StatefulWidget {
  const _Connect({required this.transport, required this.singlePhrase});
  final TutorTransport transport;
  final bool singlePhrase;
  @override
  State<_Connect> createState() => _ConnectState();
}

class _ConnectState extends State<_Connect> {
  TutorService service = TutorService.vireonix;
  final token = TextEditingController();
  String? error;
  bool get keyRequired => service == TutorService.openRouter;
  @override
  void dispose() {
    token.dispose();
    super.dispose();
  }

  void start() {
    try {
      final gateway = TutorGateway(service, transport: widget.transport, token: token.text);
      token.clear();
      Navigator.pop(context, gateway);
    } on TutorFailure catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> visit(String address) async {
    try {
      if (await launchUrl(Uri.parse(address), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) setState(() => error = 'Откройте в браузере $address');
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.sheet,
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.singlePhrase ? 'Разбор фразы' : 'Собеседник с ИИ',
                      style: AppText.display(23, height: 1.25),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Закрыть',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final item in TutorService.values)
                    ChoiceChip(
                      label: Text(item.title),
                      selected: service == item,
                      onSelected: (_) {
                        if (item != service) {
                          setState(() {
                            service = item;
                            error = null;
                            token.clear();
                          });
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                keyRequired
                    ? 'Бесплатные модели OpenRouter. Нужен свой ключ, он останется в памяти до конца диалога.'
                    : 'Без регистрации и ключа. Vireonix сам выбирает модель. Количество запросов в час ограничено.',
                style: TextStyle(color: AppColors.textDim, height: 1.4),
              ),
              if (keyRequired) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: token,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Ключ OpenRouter'),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => visit('https://openrouter.ai/settings/keys'),
                    child: const Text('Получить ключ'),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.goldWash(.09),
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.all(13),
                child: Text(
                  keyRequired
                      ? 'OpenRouter и поставщик модели получат тему, уровень и последние реплики. Они могут сохранить текст. Не указывайте личные данные.'
                      : 'Vireonix получит тему, уровень и последние реплики. Если разбор не пришёл, приложение один раз повторно отправит последнюю фразу. Сервис может сохранять переписку и использовать её для обучения ИИ. Не указывайте личные данные.',
                  style: const TextStyle(height: 1.4, fontSize: 14),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => visit(service.privacy),
                  child: const Text('Как используются данные'),
                ),
              ),
              if (error != null) SelectableText(error!, style: TextStyle(color: AppColors.red)),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: start,
                child: Text(widget.singlePhrase ? 'Выбрать сервис' : 'Начать диалог'),
              ),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
            ],
          ),
        ),
      ),
    );
  }
}
