import 'package:flutter/material.dart';

import '../core/local_ledger.dart';
import '../data/budget_repository.dart';
import '../data/budget_review.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/planner.dart';

Future<void> showStatementReview(BuildContext context, BudgetRepository repo) =>
    showDialog<void>(context: context, builder: (_) => _Review(repo));

enum _Filter {
  inbox('На сверке'),
  unclear('Нужно уточнить'),
  overlap('Возможные совпадения'),
  later('Отложено'),
  history('История решений'),
  all('Все операции');

  const _Filter(this.title);
  final String title;
  bool includes(ReviewRow e) {
    final overlap = e.group.startsWith('Возможно, учтено');
    return switch (this) {
      _Filter.inbox => e.action == ReviewAction.pending,
      _Filter.unclear => !overlap && e.action == ReviewAction.pending,
      _Filter.overlap => overlap && e.action == ReviewAction.pending,
      _Filter.later => e.action == ReviewAction.deferred,
      _Filter.history => e.decision != null,
      _Filter.all => true,
    };
  }
}

String _date(String date) => date.split('-').reversed.join('.');
String _money(int cents) => formatCents(cents, fixed: true);
String _decisionLabel(ReviewRow e) =>
    e.action == ReviewAction.pending && e.decision != null ? 'Решение отменено' : e.action.title;

class _Review extends StatefulWidget {
  final BudgetRepository repo;
  const _Review(this.repo);
  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  BudgetRepository get repo => widget.repo;
  LocalLedger get ledger => repo.session.ledger;
  late final int? owner;
  late _Filter filter = ledger.review.any(_Filter.inbox.includes)
      ? _Filter.inbox
      : ledger.pendingReviewCount > 0
      ? _Filter.later
      : _Filter.history;
  final search = TextEditingController();
  final scroll = ScrollController();
  String? selected, latest;
  String? failure;

  @override
  void initState() {
    super.initState();
    owner = repo.session.userId;
    repo.session.addListener(_onChange);
    ledger.addListener(_onChange);
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    repo.session.removeListener(_onChange);
    ledger.removeListener(_onChange);
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _open(ReviewRow? e) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      selected = e?.identity;
      failure = null;
    });
  }

  void _decide(
    ReviewRow row,
    ReviewAction action, {
    int? categoryId,
    String reason = '',
    BudgetEntry? match,
  }) {
    if (owner == null || owner != repo.session.userId) return;
    try {
      ledger.decideReview(
        owner!,
        row,
        action,
        categoryId: categoryId,
        reason: reason,
        matchedId: match?.own?.id ?? match?.trip?.expense.id,
        matchedTrip: match?.trip != null,
      );
      setState(() {
        latest = row.identity;
        if (action == ReviewAction.pending) filter = _Filter.inbox;
      });
      _open(null);
    } on Object catch (e) {
      setState(() => failure = e is StateError ? e.message : 'Не удалось сохранить. Попробуйте ещё раз.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = ledger.review.where((e) => e.identity == selected).firstOrNull;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      backgroundColor: AppColors.sheet,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: row == null ? 650 : 880, maxHeight: 730),
        child: owner != repo.session.userId
            ? const Center(child: Text('Сменился аккаунт'))
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: LayoutBuilder(
                  builder: (context, box) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (box.maxHeight >= 235 || row != null && box.maxHeight >= 104)
                        Row(
                          children: [
                            if (row != null) BackButton(onPressed: () => _open(null)),
                            Expanded(
                              child: Text(
                                row == null ? 'Сверка выписки' : 'Операция',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.display(22),
                              ),
                            ),
                            CloseButton(onPressed: () => Navigator.pop(context)),
                          ],
                        ),
                      if (failure != null && box.maxHeight > 220)
                        Text(failure!, style: TextStyle(color: AppColors.red)),
                      Expanded(
                        child: row == null
                            ? _list()
                            : _ReviewDetail(
                                key: ObjectKey(row),
                                repo: repo,
                                row: row,
                                onAction: (action, category, reason, match) =>
                                    _decide(row, action, categoryId: category, reason: reason, match: match),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _list() {
    final query = search.text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
    final rows = ledger.review
        .where(filter.includes)
        .where(
          (e) => [
            e.label,
            e.group,
            _date(e.date),
            _money(e.cents),
            e.decision?['reason'] ?? '',
          ].join().toLowerCase().replaceAll(RegExp(r'\s+'), '').contains(query),
        )
        .toList();
    if (filter == _Filter.history) {
      rows.sort((a, b) => '${b.decision?['at']}'.compareTo('${a.decision?['at']}'));
    }
    final last = ledger.review.where((e) => e.identity == latest).firstOrNull;
    final dim = TextStyle(fontSize: 13, color: AppColors.textDim);
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (box.maxHeight >= 465)
            Text(
              'Списания попадут в бюджет только после подтверждения. Ручные записи сохранятся.',
              style: dim,
            ),
          if (box.maxHeight >= 65)
            DropdownButton<_Filter>(
              isExpanded: true,
              value: filter,
              items: [
                for (final f in _Filter.values)
                  DropdownMenuItem(
                    value: f,
                    child: Text(
                      '${f.title} · ${ledger.review.where(f.includes).length}',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                if (scroll.hasClients) scroll.jumpTo(0);
                setState(() {
                  filter = value;
                  latest = null;
                  failure = null;
                });
              },
            ),
          if (box.maxHeight >= 145)
            TextField(
              controller: search,
              decoration: InputDecoration(
                hintText: 'Название, дата или сумма',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Сбросить поиск',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(search.clear),
                      ),
              ),
              onChanged: (_) {
                if (scroll.hasClients) scroll.jumpTo(0);
                setState(() {});
              },
            ),
          if (box.maxHeight >= 330)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 10,
                children: [
                  Text('Операций · ${rows.length}', style: dim),
                  if (filter != _Filter.history && filter != _Filter.all)
                    Text(_money(rows.fold<int>(0, (n, e) => n + e.cents)), style: AppText.number(17)),
                ],
              ),
            ),
          if (last != null && box.maxHeight >= 380)
            Row(
              children: [
                Expanded(
                  child: Text(_decisionLabel(last), style: TextStyle(color: AppColors.green)),
                ),
                if (last.action != ReviewAction.pending)
                  TextButton(
                    onPressed: () => _decide(last, ReviewAction.pending),
                    child: const Text('Отменить'),
                  ),
              ],
            ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(query.isNotEmpty ? 'Ничего не найдено' : 'Здесь больше нет операций'),
                          if (query.isEmpty &&
                              filter != _Filter.history &&
                              ledger.review.any(_Filter.history.includes))
                            TextButton(
                              onPressed: () => setState(() {
                                filter = _Filter.history;
                                latest = null;
                              }),
                              child: const Text('История решений'),
                            ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: scroll,
                    itemCount: rows.length,
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final e = rows[index];
                      return InkWell(
                        key: ValueKey(e.identity),
                        onTap: () => _open(e),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    e.label,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                  ),
                                  Text(_money(e.cents), style: AppText.number(15)),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text('${_date(e.date)}  ·  ${e.group}  ·  стр. ${e.page}', style: dim),
                              if (e.decision != null)
                                Text(_decisionLabel(e), style: TextStyle(color: AppColors.gold)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ReviewDetail extends StatefulWidget {
  final BudgetRepository repo;
  final ReviewRow row;
  final void Function(ReviewAction, int?, String, BudgetEntry?) onAction;
  const _ReviewDetail({super.key, required this.repo, required this.row, required this.onAction});
  @override
  State<_ReviewDetail> createState() => _ReviewDetailState();
}

class _ReviewDetailState extends State<_ReviewDetail> {
  ReviewRow get row => widget.row;
  late final info = ReviewMonth.load(widget.repo, row);
  final reason = TextEditingController();
  bool adding = false;
  int? category;
  int index = 0;
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Widget _card(String title, String name, String date, int cents, {Widget? extra}) => PlannerPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(color: AppColors.textDim, fontSize: 13)),
        const SizedBox(height: 8),
        Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(_date(date)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_money(cents), style: AppText.number(22)),
        ),
        ?extra,
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<ReviewMonth>(
    future: info,
    builder: (context, snapshot) {
      final month = snapshot.data;
      final choices = month?.matches ?? const <BudgetEntry>[];
      final match = choices.isEmpty ? null : choices[index];
      final actual = _card('Списание · стр. ${row.page}', row.label, row.date, row.cents);
      final possible = match == null
          ? PlannerPanel(
              child: Text(
                month == null
                    ? snapshot.hasError
                          ? 'Данные недоступны'
                          : 'Ищем возможное совпадение…'
                    : 'Среди доступных записей за этот месяц близкой суммы в пределах двух дней не найдено.',
              ),
            )
          : _card(
              'Возможное совпадение',
              match.own?.label ?? match.trip!.expense.label,
              match.date,
              match.cents,
              extra: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    match.trip != null
                        ? 'В поездке'
                        : LocalLedger.owns(match.own!.id)
                        ? 'Из выписки'
                        : 'Ручная запись',
                  ),
                  if (choices.length > 1)
                    TextButton(
                      onPressed: () => setState(() => index = (index + 1) % choices.length),
                      child: Text('Другая запись · ${index + 1} из ${choices.length}'),
                    ),
                ],
              ),
            );
      final total = month?.total ?? 0;
      final prev = row.decision;
      final time = DateTime.tryParse('${prev?['at']}')?.toLocal();
      return LayoutBuilder(
        builder: (context, box) => ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (box.maxWidth >= 660)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: actual),
                  const SizedBox(width: 12),
                  Expanded(child: possible),
                ],
              )
            else ...[
              actual,
              const SizedBox(height: 10),
              possible,
            ],
            const SizedBox(height: 14),
            if (prev != null) ...[
              Text(_decisionLabel(row), style: AppText.display(19)),
              if (time != null) Text(_date(time.toIso8601String().split('T').first)),
              if (prev['reason'] != row.action.title) Text('${prev['reason'] ?? ''}'),
              const SizedBox(height: 10),
            ],
            if (month?.incomplete == true)
              Text(
                'Показаны доступные записи. Итог месяца может быть неполным.',
                style: TextStyle(color: AppColors.gold),
              ),
            if (!row.resolved) ...[
              if (!adding) ...[
                Text(
                  'Выберите действие. Только «Добавить» изменит расходы.',
                  style: TextStyle(color: AppColors.textDim),
                ),
                const SizedBox(height: 8),
              ],
              if (adding && month != null) ...[
                Text(
                  'Расходы за ${row.date.substring(5, 7)}.${row.date.substring(0, 4)}',
                  style: AppText.display(19),
                ),
                const SizedBox(height: 6),
                Text('Сейчас   ${_money(total)}'),
                Text(
                  'После добавления   ${_money(total + row.cents)}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.gold),
                ),
                if (match != null) const Text('Есть похожая запись. Добавляйте только отдельную покупку.'),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Категория'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Без категории')),
                    for (final c in widget.repo.categories)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => category = v),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: reason,
                maxLength: 180,
                decoration: const InputDecoration(labelText: 'Причина, если нужна', counterText: ''),
              ),
              const SizedBox(height: 10),
              if (adding) ...[
                FilledButton(
                  onPressed: month == null
                      ? null
                      : () => widget.onAction(ReviewAction.added, category, reason.text, null),
                  child: Text('Добавить ${_money(row.cents)}'),
                ),
                TextButton(onPressed: () => setState(() => adding = false), child: const Text('Назад')),
              ] else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => widget.onAction(ReviewAction.matched, null, reason.text, match),
                      child: const Text('Уже учтено'),
                    ),
                    OutlinedButton(
                      onPressed: month == null || row.cents <= 0 ? null : () => setState(() => adding = true),
                      child: const Text('Добавить…'),
                    ),
                    TextButton(
                      onPressed: () => widget.onAction(ReviewAction.excluded, null, reason.text, null),
                      child: const Text('Не моя трата'),
                    ),
                    if (row.action != ReviewAction.deferred)
                      TextButton(
                        onPressed: () => widget.onAction(ReviewAction.deferred, null, reason.text, null),
                        child: const Text('Отложить'),
                      ),
                  ],
                ),
            ],
            if (row.action != ReviewAction.pending && !adding) ...[
              if (row.action == ReviewAction.added)
                const Text('При отмене уберём только добавленную здесь трату. Ручные записи сохранятся.'),
              TextButton.icon(
                onPressed: () => widget.onAction(ReviewAction.pending, null, '', null),
                icon: const Icon(Icons.undo_rounded),
                label: const Text('Отменить решение'),
              ),
            ],
          ],
        ),
      );
    },
  );
}
