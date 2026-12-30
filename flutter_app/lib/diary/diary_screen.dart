import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/life_store.dart';
import '../core/local_store.dart';
import '../theme.dart';
import '../widgets/common.dart';

part 'entry.dart';
part 'glass.dart';
part 'history.dart';

const _privacyHint = 'Записи доступны на всех устройствах аккаунта. Скрытие убирает их только с экрана.';
const _heading = TextStyle(fontWeight: FontWeight.bold, fontSize: 18);
TextStyle get _muted => TextStyle(color: AppColors.textDim, fontSize: 13);
const _gap = SizedBox(height: 12);
const _pad = EdgeInsets.all(14);

class DiaryScreen extends StatelessWidget {
  const DiaryScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LifeStore.changed,
    builder: (_, _) {
      final owner = LifeStore.user;
      if (owner == null) return const Center(child: Text('Войди в аккаунт, чтобы открыть дневник.'));
      final rows = <_Entry>[];
      for (final item in LifeStore.diary.entries) {
        final row = _Entry.decode(item.key, item.value);
        if (row != null) rows.add(row);
      }
      rows.sort((a, b) {
        if (a.date != b.date) return b.date.compareTo(a.date);
        if (a.time != b.time) return b.time.compareTo(a.time);
        return b.id!.compareTo(a.id!);
      });
      return _Page(key: ValueKey(owner), user: owner, rows: rows);
    },
  );
}

class _Page extends StatefulWidget {
  const _Page({super.key, required this.user, required this.rows});
  final int user;
  final List<_Entry> rows;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  String get _hideKey => 'diaryHidden::u${widget.user}';
  late bool _hidden = LocalStore.readMap(_hideKey)?['hidden'] == true;
  bool _full = false, _expanded = false, _busy = false;
  int _filter = -1, _take = 30;
  DateTime _day = _today;
  final _drafts = <DateTime, _Entry>{}, _base = <String, String>{};
  final _editor = GlobalKey(), _history = GlobalKey();
  _Entry? _undo;
  _Entry get _draft => _drafts.putIfAbsent(_day, () => _Entry(_day));
  bool get _current => mounted && LifeStore.user == widget.user;
  String _version(_Entry e) {
    final row = LifeStore.diary[e.id];
    if (row is Map && row['revisionId'] is String) return row['revisionId'];
    return jsonEncode(row);
  }

  void _toast(String message) {
    if (!_current) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reveal(GlobalKey target) {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = target.currentContext;
      if (_current && c != null) {
        Scrollable.ensureVisible(
          c,
          duration: MediaQuery.disableAnimationsOf(c) ? Duration.zero : const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _choose(DateTime date) {
    if (!_current || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _day = date;
      _filter = -1;
      _full = false;
      _expanded = _draft.path >= 0;
      _take = 30;
    });
  }

  Future<void> _toggle() async {
    if (!_current) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _hidden = !_hidden);
    try {
      await LocalStore.writeMap(_hideKey, {'hidden': _hidden}, requireSuccess: true);
    } catch (_) {
      _toast('Не удалось запомнить видимость на этом устройстве.');
    }
  }

  Future<bool> _confirm(String title, String detail, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return ok == true && _current;
  }

  Future<void> _reset() async {
    final draft = _draft;
    if (draft.id == null &&
        !await _confirm('Сбросить черновик?', 'Текст и отметки этого черновика будут удалены.', 'Сбросить')) {
      return;
    }
    if (!_current || _draft != draft) return;
    setState(() {
      _base.remove(draft.id);
      _drafts.remove(_day);
      _expanded = false;
    });
  }

  Future<bool> _write(String id, Map<String, dynamic>? data) async {
    if (!_current || _busy) return false;
    setState(() => _busy = true);
    try {
      await LifeStore.saveEntry(widget.user, id, data);
      return _current;
    } on FormatException {
      _toast('Недостаточно места для синхронизации. Сократи запись или освободи место в аккаунте.');
      return false;
    } catch (_) {
      _toast('Не удалось сохранить изменения. Попробуй ещё раз.');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final d = _draft;
    if (d.empty) {
      _toast('Выбери настроение или добавь что-нибудь к записи.');
      return;
    }
    String? id = d.id;
    if (id != null && _base[id] != _version(d)) {
      if (!await _confirm(
        'Запись изменилась на другом устройстве',
        'Можно сохранить свой черновик отдельно и оставить изменения с другого устройства.',
        'Сохранить копию',
      )) {
        return;
      }
      id = null;
    }
    if (!await _write(id ?? LifeStore.newId(), d.encode())) return;
    setState(() {
      _base.remove(d.id);
      _drafts.remove(d.date);
      _expanded = false;
      _filter = -1;
      _full = false;
      _take = 30;
    });
    _toast(d.id == null ? 'Запись добавлена' : 'Изменения сохранены');
    _reveal(_history);
  }

  void _edit(_Entry item) {
    if (!_current || _busy) return;
    final old = _drafts[item.date];
    if (old != null && old.hasDraft && old.id != item.id) {
      _toast('Сначала сохрани черновик за ${_pretty(item.date)}.');
      return;
    }
    if (old?.id != item.id) {
      _base[item.id!] = _version(item);
      _drafts[item.date] = _Entry.decode(item.id!, item.encode())!;
    }
    _choose(item.date);
    _expanded = _draft.details;
    _reveal(_editor);
  }

  Future<void> _delete(_Entry item) async {
    final original = _version(item);
    if (!await _confirm(
      'Удалить запись?',
      '${_pretty(item.date)} · ${item.time}. Удаление будет видно на других устройствах.',
      'Удалить',
    )) {
      return;
    }
    if (original != _version(item)) {
      _toast('Запись уже изменилась. Проверь её ещё раз.');
      return;
    }
    if (!await _write(item.id!, null)) return;
    setState(() {
      _undo = item;
      if (_drafts[item.date]?.id == item.id) _drafts.remove(item.date);
      _base.remove(item.id);
    });
  }

  Future<void> _restore() async {
    final row = _undo!;
    if (await _write(LifeStore.diary.containsKey(row.id) ? LifeStore.newId() : row.id!, row.encode())) {
      setState(() => _undo = null);
    }
  }

  void _help() => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Как вести дневник'),
      scrollable: true,
      content: const Text(
        'Нажми на название чувства, затем потяни уровень в стакане. Кнопки − и + меняют его на один шаг. Ноль снимает отметку. Можно выбрать несколько чувств, указать только настроение или написать пару слов.\n\n'
        'Вопросы необязательны. В дневнике может быть несколько записей за день. Недельная сводка учитывает только твои отметки.\n\n'
        '$_privacyHint Черновики остаются здесь до закрытия раздела.',
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Понятно'))],
    ),
  );

  Future<void> _pickFeeling() async {
    final d = _draft;
    final pick = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
          child: ListView(
            shrinkWrap: true,
            padding: _pad,
            children: [
              const Text('Сила чувств', style: _heading),
              _gap,
              Text('Выбери чувство и потяни уровень в стакане. Ноль снимает отметку.', style: _muted),
              for (final (i, label) in _feelings.indexed)
                ListTile(
                  leading: _dot(i),
                  title: Text(label),
                  onTap: () => Navigator.pop(ctx, i),
                  trailing: d.levels.containsKey(i) ? Text('${d.levels[i]}/10') : const Icon(Icons.add),
                ),
            ],
          ),
        ),
      ),
    );
    if (pick != null && _current && d == _draft) _selectFeeling(pick);
  }

  void _amount(int n) {
    final d = _draft;
    if (d.levels[d.active] == n && d.marker == n) return;
    setState(() {
      d.marker = n;
      if (n == 0) {
        d.levels.remove(d.active);
      } else {
        d.levels[d.active] = n;
      }
    });
  }

  void _selectFeeling(int i, {bool toggle = false}) {
    setState(() {
      _draft.active = i;
      _draft.marker = null;
      if (toggle) {
        if (_draft.levels.remove(i) == null) {
          _draft.levels[i] = 5;
        } else {
          _draft.marker = 0;
        }
      }
    });
    _reveal(_editor);
  }

  Widget _choices(String title, List<String> labels, bool Function(int) selected, ValueChanged<int> choose) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _gap,
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 6,
            children: [
              for (final (i, label) in labels.indexed)
                FilterChip(
                  label: Text(label),
                  selected: selected(i),
                  onSelected: (_) => choose(i),
                  showCheckmark: false,
                  selectedColor: AppColors.goldWash(.2),
                  side: BorderSide(color: selected(i) ? AppColors.gold : AppColors.border),
                ),
            ],
          ),
        ],
      );

  Widget _details(_Entry d) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _choices('Что чувствуешь?', _feelings, d.levels.containsKey, (i) => _selectFeeling(i, toggle: true)),
      _choices(
        'Сколько сил?',
        _energy,
        (i) => d.energy == i,
        (i) => setState(() => d.energy = d.energy == i ? -1 : i),
      ),
      _choices(
        'Что было в этот день?',
        _events,
        d.tags.contains,
        (i) => setState(() {
          if (!d.tags.remove(i)) d.tags.add(i);
        }),
      ),
      _gap,
      const Text('Хочешь подумать подробнее?', style: TextStyle(fontWeight: FontWeight.bold)),
      DropdownButton<int>(
        isExpanded: true,
        value: d.path,
        items: [
          const DropdownMenuItem(value: -1, child: Text('Без вопросов')),
          for (final (i, p) in _prompts.indexed) DropdownMenuItem(value: i, child: Text(p.first)),
        ],
        onChanged: (i) {
          if (i != null) setState(() => d.path = i);
        },
      ),
      if (d.path >= 0)
        for (final (i, prompt) in _prompts[d.path].skip(1).indexed) ...[
          _gap,
          Text(prompt),
          const SizedBox(height: 6),
          TextFormField(
            key: ValueKey((d, d.path, i)),
            initialValue: d.answers[i],
            onChanged: (v) => d.answers[i] = v,
            maxLength: 800,
            minLines: 1,
            maxLines: 5,
            decoration: const InputDecoration(counterText: '', hintText: 'По желанию'),
          ),
        ],
    ],
  );

  Widget _editorCard() {
    final d = _draft;
    return Card(
      key: _editor,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Glass(d.active, d.levels[d.active] ?? d.marker, d.mood, _pickFeeling, _amount),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 13, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (d.levels.isNotEmpty) ...[_intensities(d, (i) => _selectFeeling(i)), _gap],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(_day == _today && d.id == null ? 'Как ты сейчас?' : 'Как тебе было?', style: _heading),
                    Text(d.id != null ? 'Правка записи' : _pretty(_day), style: _muted),
                  ],
                ),
                _gap,
                Row(
                  children: [
                    for (final (i, label) in _moods.indexed)
                      Expanded(
                        child: Semantics(
                          selected: d.mood == i,
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => d.mood = d.mood == i ? -1 : i),
                            child: AnimatedContainer(
                              duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
                              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                              decoration: BoxDecoration(
                                color: d.mood == i ? _colors[i].withValues(alpha: .19) : Colors.transparent,
                                border: Border.all(color: d.mood == i ? _colors[i] : Colors.transparent),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                children: [
                                  FittedBox(
                                    child: CustomPaint(size: const Size.square(50), painter: _Face(i)),
                                  ),
                                  const SizedBox(height: 5),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      label,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                _gap,
                TextFormField(
                  key: ObjectKey(d),
                  initialValue: d.note,
                  onChanged: (v) => d.note = v,
                  maxLength: 3000,
                  maxLines: 7,
                  minLines: 2,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: 'Что хочется записать? Можно оставить пустым.',
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Row(
                    children: [
                      const Icon(Icons.tune, size: 17),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _expanded
                              ? 'Свернуть детали'
                              : d.details
                              ? 'Посмотреть детали'
                              : 'Чувства, события и вопросы',
                        ),
                      ),
                      Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                ),
                if (_expanded) ...[_details(d), _gap],
                FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.check_rounded),
                  label: Text(d.id == null ? 'Добавить запись' : 'Сохранить'),
                ),
                TextButton(onPressed: _reset, child: Text(d.id == null ? 'Сбросить черновик' : 'Отмена')),
                Text(_privacyHint, style: _muted, textAlign: TextAlign.center),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _calendar() {
    final end = _day.isAfter(_shift(_today, -5)) ? _today : _day;
    final days = List.generate(7, (i) => _shift(end, i - 6));
    return Column(
      children: [
        Row(
          children: [
            for (final date in days)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _day == date,
                  label: _pretty(date),
                  child: InkWell(
                    onTap: () => _choose(date),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: _day == date ? AppColors.goldWash(.1) : null,
                        border: Border.all(color: _day == date ? AppColors.gold : Colors.transparent),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Text(_week[date.weekday - 1], style: _muted),
                          Text('${date.day}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                          const SizedBox(height: 4),
                          SizedBox(
                            height: 5,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (final row in widget.rows.where((r) => r.date == date).take(3))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 1),
                                    child: SizedBox.square(
                                      dimension: 5,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: row.mood < 0 ? AppColors.gold : _colors[row.mood],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(1900),
                    lastDate: _today,
                  );
                  if (d != null) _choose(d);
                },
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: Text(_pretty(_day)),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: () => _choose(_today), child: const Text('Сегодня')),
          ],
        ),
        _gap,
      ],
    );
  }

  Widget _list() {
    final visible = widget.rows
        .where((e) => _full ? _filter < 0 || e.tags.contains(_filter) : e.date == _day)
        .toList();
    void filter(bool full, int tag) {
      setState(() {
        _full = full;
        _filter = tag;
        _take = 30;
      });
      _reveal(_history);
    }

    return Column(
      key: _history,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(_full ? 'Все записи' : _pretty(_day), style: _heading)),
            TextButton(onPressed: () => filter(!_full, -1), child: Text(_full ? 'За день' : 'Все записи')),
          ],
        ),
        if (_undo != null)
          TextButton.icon(
            onPressed: _restore,
            icon: const Icon(Icons.undo),
            label: const Text('Вернуть удалённую запись'),
          ),
        if (_full)
          DropdownButton<int>(
            value: _filter,
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: -1, child: Text('Все события')),
              for (final (i, t) in _events.indexed) DropdownMenuItem(value: i, child: Text(t)),
            ],
            onChanged: (v) {
              if (v != null) filter(true, v);
            },
          ),
        if (visible.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.edit_note_outlined, color: AppColors.textDim),
                  _gap,
                  Text(
                    _full ? 'Таких записей пока нет.' : 'Здесь появятся записи за этот день.',
                    style: _muted,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        for (final e in visible.take(_take))
          _Note(key: ValueKey(e.id), entry: e, full: _full, edit: () => _edit(e), remove: () => _delete(e)),
        if (visible.length > _take)
          TextButton(onPressed: () => setState(() => _take += 30), child: const Text('Показать ещё')),
        _gap,
        _Summary(_day, widget.rows, (i) => filter(true, i)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1150),
        child: Column(
          children: [
            SectionHeader(
              title: 'Дневник',
              actions: [
                IconButton(
                  onPressed: _toggle,
                  tooltip: _hidden ? 'Показать записи' : 'Скрыть записи',
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
                IconButton(onPressed: _help, tooltip: 'О дневнике', icon: const Icon(Icons.help_outline)),
              ],
            ),
            Expanded(
              child: _hidden
                  ? Center(
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: _pad,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.visibility_off_outlined, size: 40),
                              _gap,
                              const Text('Дневник скрыт', style: _heading),
                              _gap,
                              FilledButton(onPressed: _toggle, child: const Text('Показать записи')),
                            ],
                          ),
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth >= 830;
                        final editor = Column(children: [_calendar(), _editorCard()]);
                        final list = _list();
                        return AbsorbPointer(
                          absorbing: _busy,
                          child: SingleChildScrollView(
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 48),
                            child: wide
                                ? Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(flex: 11, child: editor),
                                      const SizedBox(width: 22),
                                      Expanded(flex: 10, child: list),
                                    ],
                                  )
                                : Column(children: [editor, _gap, list]),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
