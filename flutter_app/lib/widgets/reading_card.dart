import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/local_store.dart';
import '../data/book_repository.dart';
import '../data/reading_progress.dart';
import '../models/book.dart';
import '../theme.dart';
import 'net_image.dart';

class ReadingCard extends StatelessWidget {
  final Book? book;
  final ValueChanged<Book>? onOpen;
  const ReadingCard({super.key, this.book, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BookRepository>();
    final uid = repo.session.userId;
    if (uid == null) return const SizedBox.shrink();
    // Writes from this device and installs from another device both update the shelf.
    return ListenableBuilder(
      listenable: Listenable.merge([LocalStore.progressChanged, LocalStore.progressInstalled]),
      builder: (context, _) {
        if (book != null) {
          final record = ReadingProgress.find(uid, book!.bookId);
          if (record == null) {
            return Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _edit(context, uid, book!, null),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Прочитал до страницы…'),
              ),
            );
          }
          return _tile(context, uid, record);
        }
        final records = ReadingProgress.all(uid).where((e) => !repo.isRead(e.book.bookId)).toList();
        if (records.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Читаю сейчас', style: Theme.of(context).textTheme.titleMedium)),
                  if (records.length > 1)
                    TextButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        useSafeArea: true,
                        constraints: const BoxConstraints(maxWidth: 580),
                        builder: (dialog) => ListView(
                          shrinkWrap: true,
                          children: [
                            for (final r in records)
                              ListTile(
                                title: Text(r.book.title),
                                subtitle: Text(r.label),
                                onTap: () {
                                  Navigator.pop(dialog);
                                  onOpen?.call(r.book);
                                },
                              ),
                          ],
                        ),
                      ),
                      child: Text('Все · ${records.length}'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _tile(context, uid, records.first),
            ],
          ),
        );
      },
    );
  }

  Widget _tile(BuildContext context, int uid, ReadingProgress record) {
    final current = book ?? record.book;
    final cover = current.coverUrl;
    final pages = record.notes.keys.map(int.parse).toList()..sort();
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            onTap: onOpen == null ? () => _edit(context, uid, current, record) : () => onOpen!(current),
            leading: book == null && cover != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 38,
                      height: 56,
                      child: NetImage(
                        imageUrl: cover,
                        errorWidget: (_, _, _) => const Icon(Icons.menu_book_rounded),
                      ),
                    ),
                  )
                : null,
            title: Text(
              book == null ? current.title : 'Моя закладка',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(record.label, style: TextStyle(color: AppColors.gold)),
                if (record.fraction != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(
                      value: record.fraction,
                      color: AppColors.gold,
                      backgroundColor: AppColors.border,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
              ],
            ),
            trailing: IconButton(
              tooltip: 'Изменить страницу',
              onPressed: () => _edit(context, uid, current, record),
              icon: Icon(Icons.bookmark_rounded, color: AppColors.gold),
            ),
          ),
          if (book != null && pages.isNotEmpty)
            ExpansionTile(
              title: Text('Заметки и цитаты · ${pages.length}'),
              children: [
                for (final page in pages)
                  ListTile(
                    title: Text(record.notes['$page']!),
                    subtitle: Text('Страница $page'),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: () => _edit(context, uid, current, record, notePage: page),
                  ),
              ],
            )
          else if (book == null && record.notes.containsKey('${record.page}'))
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 13),
              child: Text(record.notes['${record.page}']!, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    int user,
    Book current,
    ReadingProgress? previous, {
    int? notePage,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _PageEditor(user, current, previous, notePage),
    );
  }
}

class _PageEditor extends StatefulWidget {
  final int user;
  final Book book;
  final ReadingProgress? previous;
  final int? notePage;
  const _PageEditor(this.user, this.book, this.previous, this.notePage);
  @override
  State<_PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<_PageEditor> {
  late final initial = widget.notePage ?? widget.previous?.page;
  late final page = TextEditingController(text: initial?.toString() ?? '');
  late final note = TextEditingController(
    text: widget.notePage == null ? '' : widget.previous?.notes['$initial'] ?? '',
  );
  bool busy = false;
  String? issue;
  @override
  void dispose() {
    page.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = int.tryParse(page.text);
    final total = widget.book.pageCount ?? 0;
    if (n == null || n < 1 || (total > 0 && n > total)) {
      setState(() => issue = total > 0 ? 'Укажи страницу от 1 до $total' : 'Укажи номер страницы');
      return;
    }
    setState(() => busy = true);
    try {
      final previous = ReadingProgress.find(widget.user, widget.book.bookId);
      final old = previous?.notes['$n'];
      final editing = widget.notePage != null;
      if (editing && old != widget.previous?.notes['$n']) {
        setState(() {
          busy = false;
          issue = 'Заметка изменилась. Открой её заново.';
        });
        return;
      }
      final next = editing
          ? note.text
          : note.text.trim().isEmpty
          ? null
          : [?old, note.text.trim()].join('\n');
      await ReadingProgress.save(widget.user, widget.book, n, note: next, moveBookmark: !editing);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          issue = 'Не удалось сохранить. Попробуй ещё раз.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.notePage != null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(22, 2, 22, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            editing ? 'Заметка на странице $initial' : 'Прочитал до страницы…',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          if (!editing) ...[
            TextField(
              controller: page,
              keyboardType: TextInputType.number,
              autofocus: true,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
              decoration: InputDecoration(
                labelText: 'Страница',
                suffixText: (widget.book.pageCount ?? 0) > 0 ? 'из ${widget.book.pageCount}' : null,
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: note,
            minLines: 2,
            maxLines: 5,
            autofocus: editing,
            decoration: const InputDecoration(labelText: 'Заметка или цитата'),
          ),
          if (issue != null) Text(issue!, style: TextStyle(color: AppColors.red)),
          const SizedBox(height: 18),
          FilledButton(onPressed: busy ? null : save, child: const Text('Сохранить')),
        ],
      ),
    );
  }
}
