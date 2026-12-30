import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/notebook_repository.dart';
import '../core/organizer.dart';
import 'linked_tasks.dart';
import '../models/notebook.dart';
import '../theme.dart';
import '../widgets/common.dart';

class NotebookScreen extends StatefulWidget {
  const NotebookScreen({super.key});

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen> {
  bool _showNotes = true;
  final _search = TextEditingController();
  String get query => _search.text.trim().toLowerCase();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Цвета стикеров совпадают с теми, что на сайте.
  /// В тёмных темах — приглушённые тона, в светлой — пастель: текст
  /// стикера всегда цвета темы, и фон должен с ним контрастировать.
  static Map<String, Color> get _noteColors => AppTheme.spec.isDark
      ? const {
          'yellow': Color(0xFF3A3320),
          'green': Color(0xFF1F3327),
          'blue': Color(0xFF1E2B3D),
          'pink': Color(0xFF3A2029),
        }
      : const {
          'yellow': Color(0xFFFFF1C2),
          'green': Color(0xFFD9F5DF),
          'blue': Color(0xFFDCE6FF),
          'pink': Color(0xFFFFDDE6),
        };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotebookRepository>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<NotebookRepository>();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1340),
        child: Column(
          children: [
            SectionHeader(
              title: 'Тетрадь',
              actions: [
                AddButton(
                  onPressed: _showNotes ? _addNote : _addList,
                  tooltip: _showNotes ? 'Новая заметка' : 'Новый список',
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedToggle<bool>(
                    value: _showNotes,
                    options: {
                      true: 'Заметки · ${repo.notes.length}',
                      false: 'Списки · ${repo.lists.length}',
                    },
                    onChanged: (v) => setState(() {
                      _showNotes = v;
                      _search.clear();
                    }),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: _showNotes
                      ? 'Найти заметку'
                      : 'Найти список или пункт',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Очистить поиск',
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.gold,
                backgroundColor: AppColors.sheet,
                onRefresh: () => context.read<NotebookRepository>().refresh(),
                child: _showNotes
                    ? ListenableBuilder(
                        listenable: Organizer.watch,
                        builder: (_, _) => _buildNotes(repo),
                      )
                    : _buildLists(repo),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Заметки ────────────────────────────────────────────────────────

  Widget _buildNotes(NotebookRepository repo) {
    if (repo.notes.isEmpty) {
      return const EmptyHint(emoji: '📝', text: 'Заметок пока нет');
    }
    final data = Organizer.data;
    bool pinned(Note note) => data['pin-${note.id}'] == true;
    final needle = query;
    final filtered = repo.notes
        .where((n) => '${n.title} ${n.body}'.toLowerCase().contains(needle))
        .toList();
    final fixed = filtered.where(pinned).toList(),
        other = filtered.where((n) => !pinned(n)).toList();
    if (filtered.isEmpty) {
      return const EmptyHint(emoji: '🔍', text: 'По запросу ничего не найдено');
    }
    return LayoutBuilder(
      builder: (context, box) {
        final n = (box.maxWidth / 310).floor().clamp(1, 4);
        final sections = <({String? label, List<Note> notes})>[];
        for (final (title, list) in [
          ('Закреплено', fixed),
          ('Заметки', other),
        ]) {
          if (list.isEmpty) continue;
          sections.add((label: title, notes: []));
          for (int i = 0; i < list.length; i += n) {
            sections.add((label: null, notes: list.skip(i).take(n).toList()));
          }
        }
        return ListView.builder(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: sections.length,
          itemBuilder: (_, i) {
            final row = sections[i];
            if (row.label != null) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  row.label!,
                  style: AppText.display(20, height: 1.25),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int j = 0; j < n; j++) ...[
                    if (j > 0) const SizedBox(width: 14),
                    Expanded(
                      child: j < row.notes.length
                          ? _buildNoteCard(row.notes[j], data)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNoteCard(Note note, Map<String, dynamic> data) {
    final pin = 'pin-${note.id}';
    final link = 'note-${note.id}';
    final pinned = data[pin] == true;
    Future<void> togglePin() async {
      try {
        await Organizer.set(pin, pinned ? null : true);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось сохранить закрепление.')),
          );
        }
      }
    }

    final tone = switch (note.color) {
      'green' => AppColors.green,
      'blue' => AppColors.blue,
      'pink' => AppColors.red,
      _ => AppColors.gold,
    };
    return InkWell(
      key: ValueKey(link),
      onTap: () => _editNote(note),
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 230),
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 12),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            tone.withValues(alpha: pinned ? .12 : .055),
            AppColors.surface,
          ),
          border: Border.all(color: tone.withValues(alpha: pinned ? .52 : .23)),
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: pinned ? 'Открепить заметку' : 'Закрепить заметку',
                  onPressed: note.id > 0 ? togglePin : null,
                  icon: Icon(
                    pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                    size: 18,
                    color: tone,
                  ),
                ),
                Expanded(
                  child: Text(
                    note.title.isEmpty ? 'Без названия' : note.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: note.title.isEmpty
                          ? AppColors.textDim
                          : AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Действия с заметкой',
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: (value) async {
                    if (value == 'edit') await _editNote(note);
                    if (value == 'delete') await _deleteNote(note);
                    if (value == 'task' && mounted) {
                      await createLinkedTask(
                        context,
                        link,
                        note.title.isEmpty ? note.body : note.title,
                      );
                    }
                    if (value == 'pin') await togglePin();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'pin',
                      enabled: note.id > 0,
                      child: Text(pinned ? 'Открепить' : 'Закрепить'),
                    ),
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Редактировать'),
                    ),
                    PopupMenuItem(
                      value: 'task',
                      enabled: note.id > 0,
                      child: const Text('Создать задачу'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Удалить заметку'),
                    ),
                  ],
                ),
              ],
            ),
            if (note.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 4),
                child: Text(
                  note.body,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textDim,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ),
            if (data[link] is List) LinkedTasks(link),
          ],
        ),
      ),
    );
  }

  Future<void> _addNote() async {
    final result = await _noteDialog();
    if (result == null || !mounted) return;
    await context.read<NotebookRepository>().addNote(
      title: result.$1,
      body: result.$2,
      color: result.$3,
    );
  }

  Future<void> _editNote(Note note) async {
    final result = await _noteDialog(note: note);
    if (result == null || !mounted) return;
    await context.read<NotebookRepository>().updateNote(
      note,
      title: result.$1,
      body: result.$2,
      color: result.$3,
    );
  }

  Future<void> _deleteNote(Note note) async {
    final ok = await confirmDelete(
      context,
      note.title.isEmpty ? 'Заметка' : note.title,
    );
    if (!ok || !mounted) return;
    final repo = context.read<NotebookRepository>(), owner = Organizer.user;
    await repo.removeNote(note);
    if (mounted &&
        owner == Organizer.user &&
        !repo.notes.any((n) => n.id == note.id)) {
      await Organizer.update({'pin-${note.id}': null, 'note-${note.id}': null});
    }
  }

  /// Возвращает (title, body, color).
  Future<(String, String, String)?> _noteDialog({Note? note}) {
    final titleController = TextEditingController(text: note?.title ?? '');
    final bodyController = TextEditingController(text: note?.body ?? '');
    var color = note?.color ?? 'yellow';

    return showDialog<(String, String, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocalState) => AlertDialog(
          scrollable: true,
          backgroundColor: AppColors.sheet,
          title: Text(
            note == null ? 'Новая заметка' : 'Заметка',
            style: TextStyle(color: AppColors.text, fontSize: 17),
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  autofocus: note == null,
                  decoration: const InputDecoration(hintText: 'Заголовок'),
                  style: TextStyle(color: AppColors.text),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyController,
                  minLines: 4,
                  maxLines: 10,
                  decoration: const InputDecoration(hintText: 'Текст'),
                  style: TextStyle(color: AppColors.text),
                ),
                const SizedBox(height: 14),
                Row(
                  children: _noteColors.entries.map((e) {
                    final selected = color == e.key;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setLocalState(() => color = e.key),
                        child: Container(
                          height: 30,
                          width: 30,
                          decoration: BoxDecoration(
                            color: e.value,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? AppColors.gold
                                  : AppColors.border,
                              width: selected ? 2 : 1,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, (
                titleController.text.trim(),
                bodyController.text.trim(),
                color,
              )),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Списки дел ─────────────────────────────────────────────────────

  Widget _buildLists(NotebookRepository repo) {
    if (repo.lists.isEmpty) {
      return const EmptyHint(emoji: '📋', text: 'Списков пока нет');
    }
    final needle = query;
    final lists = repo.lists
        .where(
          (l) =>
              l.name.toLowerCase().contains(needle) ||
              repo
                  .itemsOf(l.id)
                  .any((i) => i.title.toLowerCase().contains(needle)),
        )
        .toList();
    if (lists.isEmpty) {
      return const EmptyHint(emoji: '🔍', text: 'По запросу ничего не найдено');
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: lists.map((list) => _buildListCard(repo, list)).toList(),
    );
  }

  Widget _buildListCard(NotebookRepository repo, Checklist list) {
    final items = repo.itemsOf(list.id);
    final done = repo.doneCountOf(list.id);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Theme(
        // Убираем стандартные разделители раскрывающегося блока.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.only(bottom: 6),
          leading: Text(list.emoji, style: const TextStyle(fontSize: 20)),
          title: Text(
            list.name,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            items.isEmpty ? 'пусто' : '$done из ${items.length}',
            style: TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
          trailing: PopupMenuButton<String>(
            icon: Icon(Icons.more_horiz, color: AppColors.textDim),
            color: AppColors.sheet,
            onSelected: (value) {
              if (value == 'add') _addItem(list);
              if (value == 'delete') _deleteList(list);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'add', child: Text('Добавить пункт')),
              PopupMenuItem(value: 'delete', child: Text('Удалить список')),
            ],
          ),
          children: [
            ...items.map(
              (item) => ListTile(
                dense: true,
                onTap: () =>
                    context.read<NotebookRepository>().toggleItem(item),
                leading: Icon(
                  item.done ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 20,
                  color: item.done ? AppColors.green : AppColors.textDim,
                ),
                title: Text(
                  item.title,
                  style: TextStyle(
                    color: item.done ? AppColors.textDim : AppColors.text,
                    fontSize: 14,
                    decoration: item.done ? TextDecoration.lineThrough : null,
                    decorationColor: AppColors.textDim,
                  ),
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Действия с пунктом',
                  icon: const Icon(Icons.more_horiz_rounded),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Удалить пункт'),
                    ),
                  ],
                  onSelected: (_) async {
                    if (await confirmDelete(context, item.title) && mounted) {
                      await context.read<NotebookRepository>().removeItem(item);
                    }
                  },
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _addItem(list),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Добавить пункт'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addList() async {
    final name = await promptText(
      context,
      title: 'Новый список',
      hint: 'Название',
    );
    if (name == null || name.isEmpty || !mounted) return;
    await context.read<NotebookRepository>().addList(name);
  }

  Future<void> _addItem(Checklist list) async {
    final title = await promptText(
      context,
      title: list.name,
      hint: 'Что добавить',
    );
    if (title == null || title.isEmpty || !mounted) return;
    await context.read<NotebookRepository>().addItem(list.id, title);
  }

  Future<void> _deleteList(Checklist list) async {
    final ok = await confirmDelete(
      context,
      'Список «${list.name}» и все его пункты',
    );
    if (!ok || !mounted) return;
    await context.read<NotebookRepository>().removeList(list);
  }
}
