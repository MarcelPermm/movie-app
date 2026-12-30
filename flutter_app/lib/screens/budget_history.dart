import 'package:flutter/material.dart';
import '../data/budget_repository.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _View {
  list('Обычный список'),
  merchant('По заведениям'),
  day('По дням'),
  category('По категориям'),
  trip('По поездкам');

  const _View(this.label);
  final String label;
}

enum _Order {
  date('По дате'),
  amount('По сумме'),
  count('По частоте');

  const _Order(this.label);
  final String label;
}

/// Groups are projections of the visible ledger, never additional transactions.
class BudgetHistory extends StatefulWidget {
  const BudgetHistory({
    super.key,
    required this.rows,
    required this.repo,
    required this.dayLabel,
    required this.tile,
    required this.chronological,
    this.categoryOnly = false,
  });
  final List<BudgetEntry> rows;
  final BudgetRepository repo;
  final String Function(String) dayLabel;
  final Widget Function(BudgetEntry) tile;
  final Widget chronological;
  final bool categoryOnly;

  @override
  State<BudgetHistory> createState() => _BudgetHistoryState();
}

class _Group {
  final String title;
  final entries = <BudgetEntry>[];
  int cents = 0;
  String date = '';
  _Group(this.title);
  void add(BudgetEntry e) {
    entries.add(e);
    cents += e.cents;
    if (e.date.compareTo(date) > 0) date = e.date;
  }
}

class _BudgetHistoryState extends State<BudgetHistory> {
  _View mode = _View.list;
  _Order sort = _Order.date;
  int limit = 10;
  final open = <String>{};

  (String, String) _key(BudgetEntry e, _View view) {
    final trip = e.trip;
    final repo = widget.repo;
    if (view == _View.day) return (e.date, widget.dayLabel(e.date));
    if (view == _View.trip) {
      return trip == null
          ? ('none', 'Без поездки')
          : ('${trip.tripId}', repo.tripLabelOf(trip.tripId, fallback: trip.tripName));
    }
    if (view == _View.category) {
      if (trip != null) return ('trip', 'Поездки');
      final c = repo.categoryById(e.own?.categoryId);
      return ('${c?.id}', c?.name ?? 'Без категории');
    }
    final name = (e.own?.label ?? trip!.expense.label).trim().replaceAll(RegExp(r'\s+'), ' ');
    return (name.toLowerCase().replaceAll('ё', 'е'), name);
  }

  Widget _menu<T>(
    String tooltip,
    String text,
    IconData icon,
    List<T> options,
    T active,
    String Function(T) name,
    ValueChanged<T> action,
  ) => PopupMenuButton<T>(
    tooltip: tooltip,
    position: PopupMenuPosition.under,
    initialValue: active,
    onSelected: (v) => setState(() {
      action(v);
      open.clear();
      limit = 10;
    }),
    itemBuilder: (_) => [
      for (final v in options) CheckedPopupMenuItem<T>(value: v, checked: v == active, child: Text(name(v))),
    ],
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(color: AppColors.border),
        color: AppColors.surfaceHigh,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.gold),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final flat = mode == _View.list;
    final dates = flat && sort == _Order.date;
    if (widget.rows.isEmpty) return widget.chronological;
    final groups = <String, _Group>{};
    if (!dates) {
      for (final e in widget.rows) {
        final (key, title) = _key(e, mode);
        (groups[key] ??= _Group(title)).add(e);
      }
    }
    final sorted = groups.entries.toList()
      ..sort((a, b) {
        final x = a.value, y = b.value;
        final order = switch (sort) {
          _Order.date => y.date.compareTo(x.date),
          _Order.amount => y.cents.compareTo(x.cents),
          _Order.count => y.entries.length.compareTo(x.entries.length),
        };
        return order != 0 ? order : y.date.compareTo(x.date);
      });
    final items = flat && !dates ? (sorted.expand((g) => g.value.entries).toList()) : <BudgetEntry>[];
    if (flat && sort == _Order.amount) items.sort((a, b) => b.cents.compareTo(a.cents));
    final count = flat ? items.length : sorted.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _menu(
              'Сгруппировать',
              'Сгруппировать',
              Icons.layers_outlined,
              [
                for (final v in _View.values)
                  if (!widget.categoryOnly || v != _View.category && v != _View.trip) v,
              ],
              mode,
              (v) => v.label,
              (v) {
                mode = v;
                sort = v == _View.list || v == _View.day ? _Order.date : _Order.amount;
              },
            ),
            _menu(
              'Сортировка',
              sort.label,
              Icons.swap_vert_rounded,
              _Order.values,
              sort,
              (v) => v.label,
              (v) => sort = v,
            ),
          ],
        ),
        if (!flat)
          Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              label: Text(mode.label),
              deleteButtonTooltipMessage: 'Вернуться к обычному списку',
              onDeleted: () => setState(() {
                mode = _View.list;
                sort = _Order.date;
                open.clear();
                limit = 10;
              }),
            ),
          ),
        if (dates)
          widget.chronological
        else if (flat)
          ...items.take(limit).map(widget.tile)
        else
          for (final pair in sorted.take(limit)) ...[
            InkWell(
              onTap: () => setState(() {
                if (!open.add(pair.key)) open.remove(pair.key);
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pair.value.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Операций · ${pair.value.entries.length}',
                            style: TextStyle(color: AppColors.textDim, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatCents(pair.value.cents),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Icon(
                      open.contains(pair.key) ? Icons.expand_less : Icons.expand_more,
                      color: AppColors.gold,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
            if (open.contains(pair.key)) ...pair.value.entries.map(widget.tile),
            const Divider(height: 1),
          ],
        if (count > limit)
          TextButton(onPressed: () => setState(() => limit += 20), child: Text('Показать ещё · ${count - limit}')),
      ],
    );
  }
}
