import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/life_store.dart';
import '../core/local_store.dart';
import '../theme.dart';

part 'entry.dart';
part 'editor.dart';
part 'summary.dart';
part 'month.dart';
part 'glass.dart';
part 'history.dart';
part 'window.dart';

const _privacyHint = 'Записи синхронизируются. Войти можно по логину. Скрытие не защищает аккаунт.';
TextStyle get _heading => AppText.display(22, height: 1.25);
TextStyle get _muted =>
    TextStyle(color: Color.lerp(AppColors.textDim, AppColors.text, .38), fontSize: 13, fontWeight: FontWeight.w600);
const _gap = SizedBox(height: 12);
const _pad = EdgeInsets.all(14);

class DiaryScreen extends StatelessWidget {
  const DiaryScreen({super.key});
  static final _index = Object();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LifeStore.changed,
    builder: (_, _) {
      final owner = LifeStore.user;
      if (owner == null) return const Center(child: Text('Войди в аккаунт, чтобы открыть дневник.'));
      final (entries, hidden) = LocalStore.organizerView(_index, (doc) {
        final source = doc['diaryV6'];
        final diary = source is Map<String, dynamic> ? source : const <String, dynamic>{};
        final rows = <_Entry>[];
        final hiddenIds = <String>{};
        for (final item in diary.entries) {
          // A future or malformed entry may be undecodable on an older device.
          // Its raw privacy marker still applies to every local draft of it.
          final raw = item.value;
          if (raw is Map && raw['hidden'] == true) hiddenIds.add(item.key);
          final row = _Entry.decode(item.key, raw);
          if (row != null) rows.add(row);
        }
        rows.sort((a, b) {
          if (a.date != b.date) return b.date.compareTo(a.date);
          if (a.time != b.time) return b.time.compareTo(a.time);
          return b.id!.compareTo(a.id!);
        });
        return (List<_Entry>.unmodifiable(rows), Set<String>.unmodifiable(hiddenIds));
      });
      return _Page(key: ValueKey(owner), user: owner, rows: entries, hiddenIds: hidden);
    },
  );
}

class _Page extends StatefulWidget {
  const _Page({super.key, required this.user, required this.rows, required this.hiddenIds});
  final Set<String> hiddenIds;
  final int user;
  final List<_Entry> rows;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  String get _hideKey => 'diaryHidden::u${widget.user}';
  late bool _hidden = LocalStore.readMap(_hideKey)?['hidden'] == true;
  bool _full = false, _expanded = false, _busy = false, _private = false;
  bool _showGlass = false, _showPaths = false;
  int _filter = -1, _take = 30;
  String _query = '';
  DateTime? _month;
  final _extras = GlobalKey();
  DateTime _day = _today;
  final _drafts = <_Entry>[];
  final _editor = GlobalKey(), _history = GlobalKey(), _glass = GlobalKey(), _prompt = GlobalKey();
  final _writing = FocusNode();
  _Entry? _undo;
  String get _draftKey => 'diaryDrafts::u${widget.user}';
  Iterable<_Entry> get _visible => widget.rows.where((e) => !e.hidden);
  _Entry? _findDraft(DateTime day) => _drafts.where((d) => d.date == day && d.hidden == _private).firstOrNull;
  _Entry get _draft {
    final previous = _findDraft(_day);
    if (previous != null) return previous;
    final d = _Entry(_day)..hidden = _private;
    _drafts.add(d);
    return d;
  }

  @override
  void initState() {
    super.initState();
    final stored = LocalStore.readMap(_draftKey)?['drafts'];
    if (stored is List) {
      for (final item in stored.whereType<Map>()) {
        final d = _Entry.decode(item['id'] is String ? item['id'] : null, item, draft: true);
        if (d != null) _drafts.add(d);
      }
    }
    _honorPrivacy();
  }

  @override
  void didUpdateWidget(_Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    _honorPrivacy();
  }

  void _honorPrivacy() {
    // A remote hide during local editing also removes the open draft from
    // the public editor. Its base revision stays intact for conflict checks.
    final hiddenIds = widget.hiddenIds;
    var changed = false;
    for (final d in _drafts) {
      if (!d.hidden && hiddenIds.contains(d.id)) {
        d.hidden = true;
        changed = true;
      }
    }
    if (changed) {
      _showPaths = _showGlass = _expanded = false;
      _persist();
    }
    if (hiddenIds.contains(_undo?.id)) _undo?.hidden = true;
  }

  @override
  void dispose() {
    _writing.dispose();
    super.dispose();
  }

  Future<void> _persist() async {
    if (!_current) return;
    try {
      await LocalStore.writeMap(_draftKey, {
        'drafts': [
          for (final d in _drafts)
            if (d.hasDraft) d.encode(draft: true),
        ],
      }, requireSuccess: true);
    } catch (_) {
      _toast('Не удалось обновить черновик на устройстве. Проверь свободное место.');
    }
  }

  void _change(VoidCallback change) {
    if (!_current || _busy) return;
    setState(change);
    _persist();
  }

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
    if (!_current || _busy || date.year < 1900) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _day = date;
      _filter = -1;
      _full = _private;
      _collapse();
      _take = 30;
    });
  }

  void _collapse() {
    _month = null;
    _expanded = _showPaths = _showGlass = false;
    _drafts.removeWhere((d) => !d.hasDraft);
    _query = '';
  }

  void _switchFolder() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _private = !_private;
      _full = _private;
      _filter = -1;
      _take = 30;
      _collapse();
    });
    _reveal(_private ? _history : _editor);
  }

  Future<void> _toggle() async {
    if (!_current) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _hidden = !_hidden;
      _private = _full = false;
      _collapse();
    });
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
        scrollable: true,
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
    _change(() {
      _drafts.remove(draft);
      _collapse();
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
    if (id != null && d.base != _version(d)) {
      if (!await _confirm(
        'Запись изменилась на другом устройстве',
        'Можно сохранить свой черновик отдельно и оставить изменения с другого устройства.',
        'Сохранить копию',
      )) {
        return;
      }
      if (d != _draft) return;
      final current = LifeStore.diary[id];
      if (current is Map && current['hidden'] == true) d.hidden = true;
      id = null;
    }
    if (!await _write(id ?? LifeStore.newId(), d.encode())) return;
    _change(() {
      _drafts.remove(d);
      _collapse();
      _filter = -1;
      _full = _private;
      _take = 30;
    });
    _toast(id == null ? 'Запись добавлена' : 'Изменения сохранены');
    _reveal(_history);
  }

  void _edit(_Entry item) {
    if (!_current || _busy) return;
    final old = _findDraft(item.date);
    if (old != null && old.hasDraft && old.id != item.id) {
      _toast('Сначала сохрани черновик за ${_pretty(item.date)}.');
      return;
    }
    if (old?.id != item.id) {
      _drafts.remove(old);
      _drafts.add(_Entry.decode(item.id!, item.encode())!..base = _version(item));
    }
    _choose(item.date);
    _expanded = _draft.energy >= 0 || _draft.tags.isNotEmpty;
    _showGlass = _draft.levels.isNotEmpty;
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
    _change(() {
      _undo = item;
      _drafts.removeWhere((d) => d.id == item.id);
    });
  }

  Future<void> _restore() async {
    final row = _undo!;
    if (!_current || _busy) return;
    if (await _write(LifeStore.diary.containsKey(row.id) ? LifeStore.newId() : row.id!, row.encode())) {
      setState(() => _undo = null);
    }
  }

  Future<void> _changeVisibility(_Entry item) async {
    final version = _version(item);
    if (!await _confirm(
      item.hidden ? 'Вернуть запись?' : 'Скрыть запись?',
      item.hidden
          ? 'Она снова появится в истории, поиске, календаре и итогах.'
          : 'Её можно будет открыть в разделе «Скрытые записи». Старые версии приложения могут показать её после синхронизации. $_privacyHint',
      item.hidden ? 'Вернуть' : 'Скрыть',
    )) {
      return;
    }
    if (version != _version(item)) {
      _toast('Запись уже изменилась. Проверь её ещё раз.');
      return;
    }
    final raw = LifeStore.diary[item.id];
    if (raw is! Map<String, dynamic>) return;
    if (!await _write(item.id!, {...raw, 'hidden': !item.hidden})) return;
    _change(() {
      for (final d in _drafts.where((d) => d.id == item.id)) {
        d.hidden = !item.hidden;
        if (d.base == version) d.base = _version(item);
      }
    });
    _toast(item.hidden ? 'Запись снова в дневнике' : 'Запись скрыта');
  }

  void _help() => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Как вести дневник'),
      scrollable: true,
      content: const Text(
        'Выбери настроение и нажми «Сохранить». Можно написать только заметку. В один день помещается несколько записей.\\n\\n'
        'Стакан показывает силу выбранного чувства. Нажми или потяни уровень, используй кнопки − и + или стрелки. Ноль снимает отметку. Запас сил отмечается отдельно.\\n\\n'
        'Вопросы можно пропустить. Если хочется остановиться, сделай паузу или сохрани то, что уже есть.\\n\\n'
        'Черновики остаются на этом устройстве. $_privacyHint Кнопка вверху скрывает дневник только здесь. Скрытие отдельной записи синхронизируется. В старых версиях запись может быть видна.',
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Понятно'))],
    ),
  );

  Future<void> _pickFeeling() async {
    final d = _draft;
    FocusManager.instance.primaryFocus?.unfocus();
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
              Text('Сила чувств', style: _heading),
              _gap,
              Text('Выбери чувство, затем задай его силу от 0 до 10. Ноль снимает отметку.', style: _muted),
              for (final (i, label) in _feelings.indexed)
                ListTile(
                  leading: _dot(i),
                  title: Text(label),
                  onTap: () => Navigator.pop(ctx, i),
                  trailing: const Icon(Icons.chevron_right_rounded),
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
    _change(() {
      d.marker = n;
      if (n == 0) {
        d.levels.remove(d.active);
      } else {
        d.levels[d.active] = n;
      }
    });
  }

  void _selectFeeling(int i) {
    _change(() {
      _showGlass = true;
      _expanded = _showPaths = false;
      _draft.active = i;
      _draft.marker = null;
    });
    _reveal(_glass);
  }

  Future<void> _pickDate() async {
    final today = _today;
    final date = await showDatePicker(
      context: context,
      initialDate: _month ?? _day,
      firstDate: DateTime(1900),
      lastDate: [_day, today, ?_month].reduce((a, b) => a.isAfter(b) ? a : b),
    );
    if (date == null || !_current) return;
    final hasEntries = _month != null && _visible.any((row) => row.date == date);
    _choose(date);
    _reveal(hasEntries ? _history : _editor);
  }

  Widget _calendar(bool wide) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: AppColors.text, padding: const EdgeInsets.only(right: 6)),
          onPressed: _pickDate,
          icon: Icon(Icons.calendar_month_outlined, color: AppColors.gold, size: 20),
          label: Text(_pretty(_day), style: AppText.display(wide ? 29 : 22, height: 1.25)),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (wide) TextButton(onPressed: () => _choose(_shift(_today, -1)), child: const Text('Вчера')),
            if (wide || _day != _today) TextButton(onPressed: () => _choose(_today), child: const Text('Сегодня')),
            TextButton.icon(
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _month = DateTime(_day.year, _day.month));
              },
              icon: const Icon(Icons.calendar_view_month_rounded, size: 19),
              label: const Text('Месяц'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _list(bool wide) {
    final query = _query.trim().toLowerCase();
    final visible = widget.rows.where((e) {
      if (e.hidden != _private) return false;
      if (!_full) return e.date == _day;
      if (_filter >= 0 && !e.tags.contains(_filter)) return false;
      return query.isEmpty ||
          e.note.toLowerCase().contains(query) ||
          e.answered.any((p) => e.answersFor(p).any((s) => s.toLowerCase().contains(query)));
    });
    void filter(bool full, int tag) {
      setState(() {
        _full = full;
        if (!full) _query = '';
        _filter = tag;
        _take = 30;
      });
      _reveal(_history);
    }

    final notes = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _private
                    ? 'Скрытые записи'
                    : _full
                    ? 'Все записи'
                    : 'Записи за день',
                style: _heading,
              ),
            ),
            if (!_private)
              TextButton(onPressed: () => filter(!_full, -1), child: Text(_full ? 'За день' : 'Все записи')),
          ],
        ),
        if (_undo != null && _undo!.hidden == _private)
          TextButton.icon(
            onPressed: _restore,
            icon: const Icon(Icons.undo),
            label: const Text('Вернуть удалённую запись'),
          ),
        if (_full && !_private)
          TextField(
            key: ValueKey(('query', _private)),
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(hintText: 'Поиск по записям', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() {
              _query = v;
              _take = 30;
            }),
          ),
        if (_full && !_private)
          DropdownButton<int>(
            value: _filter,
            itemHeight: null,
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
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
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
          _Note(
            key: ValueKey(e.id),
            entry: e,
            full: _full,
            edit: () => _edit(e),
            changeVisibility: () => _changeVisibility(e),
            remove: () => _delete(e),
          ),
        if (visible.skip(_take).isNotEmpty)
          TextButton(onPressed: () => setState(() => _take += 30), child: const Text('Показать ещё')),
      ],
    );
    return Column(
      key: _history,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_private)
          notes
        else ...[
          _calendar(wide),
          _Summary(_day, _visible.toList(), (i) => filter(true, i), (date) {
            _choose(date);
            _reveal(_history);
          }, notes),
          _gap,
          TextButton.icon(
            onPressed: _switchFolder,
            icon: const Icon(Icons.visibility_off_outlined),
            label: const Text('Скрытые записи'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1310),
        child: Column(
          children: [
            Row(
              children: [
                if (_month != null || _private)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: IconButton(
                      onPressed: _private ? _switchFolder : () => setState(() => _month = null),
                      tooltip: 'Вернуться в дневник',
                      icon: const Icon(Icons.arrow_back),
                    ),
                  ),
                Expanded(
                  child: _DiaryTitle(
                    title: _private
                        ? 'Скрытые'
                        : _month != null
                        ? 'Месяц'
                        : 'Дневник',
                    actions: [
                      if (_month != null)
                        if (MediaQuery.sizeOf(context).width >= 830)
                          TextButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(Icons.calendar_month_outlined, size: 20),
                            label: const Text('Выбрать дату'),
                          )
                        else
                          IconButton(
                            onPressed: _pickDate,
                            tooltip: 'Выбрать дату',
                            icon: const Icon(Icons.calendar_month_outlined),
                          ),
                      IconButton(
                        onPressed: _toggle,
                        tooltip: _hidden ? 'Показать записи' : 'Скрыть записи',
                        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      ),
                      if (!_private && _month == null)
                        IconButton(onPressed: _help, tooltip: 'О дневнике', icon: const Icon(Icons.help_outline)),
                    ],
                  ),
                ),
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
                              Text('Дневник скрыт', style: _heading),
                              _gap,
                              FilledButton(onPressed: _toggle, child: const Text('Показать записи')),
                            ],
                          ),
                        ),
                      ),
                    )
                  : _month != null
                  ? _Month(
                      month: _month!,
                      selected: _day,
                      rows: _visible,
                      onPage: (m) => setState(() => _month = m),
                      onDay: (date) {
                        final hasEntries = _visible.any((r) => r.date == date);
                        _choose(date);
                        _reveal(hasEntries ? _history : _editor);
                      },
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth >= 830;
                        final editor = Column(
                          children: [
                            if (!_private || _draft.id != null) _editorCard(context),
                            if (!_private) ...[
                              _gap,
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.visibility_off_outlined, size: 16, color: AppColors.textDim),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(_privacyHint, style: _muted)),
                                ],
                              ),
                              _gap,
                            ],
                          ],
                        );
                        final list = _list(wide);
                        return AbsorbPointer(
                          absorbing: _busy,
                          child: SingleChildScrollView(
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 4, wide ? 24 : 14, 48),
                            child: wide && (!_private || _draft.id != null)
                                ? Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(flex: 11, child: editor),
                                      const SizedBox(width: 52),
                                      Expanded(flex: 10, child: list),
                                    ],
                                  )
                                : Column(children: [editor, if (!_private) const Divider(height: 32), list]),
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

class _DiaryTitle extends StatelessWidget {
  const _DiaryTitle({required this.title, required this.actions});
  final String title;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 830;
    final compact = MediaQuery.textScalerOf(context).scale(16) > 21;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 14, vertical: wide ? 16 : 8),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppText.display(
                    compact
                        ? 18
                        : wide
                        ? 33
                        : 25,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}
