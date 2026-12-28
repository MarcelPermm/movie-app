import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/organizer.dart';
import '../data/task_repository.dart';
import '../models/json.dart';
import '../theme.dart';
import 'tasks_screen.dart';

List<int> _ids(Map<String, dynamic> data, String key) {
  final raw = data[key];
  return raw is List ? raw.whereType<int>().toList() : [];
}

/// The original note/goal remains unchanged. Only attach the server's stable ID.
Future<void> createLinkedTask(BuildContext context, String key, String source) async {
  final owner = Organizer.user;
  final repo = context.read<TaskRepository?>();
  final messenger = ScaffoldMessenger.of(context);
  if (owner == null || repo == null || key.contains('--')) {
    messenger.showSnackBar(const SnackBar(content: Text('Дождись синхронизации записи.')));
    return;
  }
  final result = await showDialog<(String, DateTime)>(
    context: context,
    builder: (_) => _NewStep(source: source, day: repo.day),
  );
  if (result == null || !context.mounted || owner != Organizer.user) return;
  int? id;
  try {
    id = await repo.addLinked(result.$1, result.$2);
    if (owner != Organizer.user) return;
    if (id == null) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Задача не подтверждена. Проверь соединение и список задач.')),
        );
      }
      return;
    }
    final data = Organizer.data;
    await Organizer.update({
      key: <int>{..._ids(data, key), id}.toList(),
      'task-link-$id': {'date': ymd(result.$2), 'title': result.$1},
    });
    if (messenger.mounted && owner == Organizer.user) {
      messenger.showSnackBar(const SnackBar(content: Text('Задача добавлена и связана с записью.')));
    }
  } catch (_) {
    if (messenger.mounted && owner == Organizer.user) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            id == null ? 'Проверь соединение и список задач.' : 'Задача создана, но связь не сохранилась.',
          ),
        ),
      );
    }
  }
}

class _NewStep extends StatefulWidget {
  final String source;
  final DateTime day;
  const _NewStep({required this.source, required this.day});
  @override
  State<_NewStep> createState() => _NewStepState();
}

class _NewStepState extends State<_NewStep> {
  late DateTime day = widget.day;
  String title = '';
  void submit() {
    if (title.isNotEmpty) Navigator.pop(context, (title, day));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Связанная задача'),
    content: SizedBox(
      width: 380,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.source,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textDim),
          ),
          const SizedBox(height: 14),
          TextField(
            autofocus: true,
            maxLength: 200,
            onChanged: (s) => setState(() => title = s.trim()),
            onSubmitted: (_) => submit(),
            decoration: const InputDecoration(labelText: 'Следующее действие', hintText: 'Выбрать билеты'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text('${day.day}.${day.month.toString().padLeft(2, '0')}.${day.year}'),
            onPressed: () async {
              final next = await showDatePicker(
                context: context,
                initialDate: day,
                firstDate: DateTime(day.year - 10),
                lastDate: DateTime(day.year + 10, 12, 31),
                helpText: 'День задачи',
                cancelText: 'Отмена',
                confirmText: 'Выбрать',
              );
              if (mounted && next != null) setState(() => day = next);
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
      FilledButton(onPressed: title.isEmpty ? null : submit, child: const Text('Создать задачу')),
    ],
  );
}

class LinkedTasks extends StatelessWidget {
  final String record;
  const LinkedTasks(this.record, {super.key});
  @override
  Widget build(BuildContext context) {
    final repo = context.watch<TaskRepository?>();
    if (repo == null) return const SizedBox.shrink();
    final data = Organizer.data;
    final ids = _ids(data, record).where((id) => data['task-link-$id'] is Map);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (final id in ids) _step(context, repo, id, data['task-link-$id'] as Map)],
    );
  }

  Widget _step(BuildContext context, TaskRepository repo, int id, Map info) {
    final current = repo.tasks.where((t) => t.id == id).firstOrNull;
    final date = DateTime.tryParse(current?.date ?? info['date']?.toString() ?? '');
    final title = current?.title ?? info['title']?.toString() ?? 'Задача';
    final done = current?.isDone == true;
    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        foregroundColor: AppColors.text,
      ),
      onPressed: date == null
          ? null
          : () {
              repo.setDay(date);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const Scaffold(
                    appBar: null,
                    body: SafeArea(
                      child: Column(
                        children: [
                          Align(alignment: Alignment.centerLeft, child: BackButton()),
                          Expanded(child: TasksScreen()),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.task_alt_rounded,
            color: done ? AppColors.green : AppColors.gold,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(decoration: done ? TextDecoration.lineThrough : null),
            ),
          ),
          if (date != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '${date.day}.${date.month.toString().padLeft(2, '0')}',
                style: TextStyle(fontSize: 12, color: AppColors.textDim),
              ),
            ),
          const Icon(Icons.chevron_right, size: 18),
        ],
      ),
    );
  }
}
