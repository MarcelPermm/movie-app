part of 'trip_detail_screen.dart';

Future<DateTime?> _pickTripDay(BuildContext context, DateTime day) => showDatePicker(
  context: context,
  initialDate: day,
  firstDate: DateTime(day.year - 10),
  lastDate: DateTime(day.year + 10, 12, 31),
);

extension _TripPayments on _TripDetailScreenState {
  Widget _moneySummary(_TripCalendar cal, int planned) {
    Widget line(String label, int cents) => Row(
      children: [
        Expanded(child: Text(label)),
        if (!_hide) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(formatCents(cents), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ],
    );
    Widget block(String label, List<TripExpense> list) => ExpansionTile(
      tilePadding: EdgeInsets.zero,
      key: PageStorageKey('ledger-$label'),
      title: line(label, _sum(list)),
      children: [
        for (final row in list)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (row.date.isNotEmpty) Text(_dayLabel(row.date), style: kEyebrowStyle),
              _buildExpenseTile(row),
            ],
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Вся поездка', style: AppText.display(23, height: 1.2)),
          if (!_hide) ...[
            const SizedBox(height: 10),
            TripBudget(actualCents: _sum(cal.rows), planned: planned),
            if (cal.outstanding > 0) Text('Запланировано ещё ${formatMoney(cal.outstanding)}'),
          ],
          if (cal.advances.isNotEmpty) block('Авансы', cal.advances),
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: line('В поездке', cal.inTrip)),
          if (cal.later.isNotEmpty) block('После поездки', cal.later),
          if (cal.refunds.isNotEmpty) block('Возвраты', cal.refunds),
          if (cal.undated.isNotEmpty) block('Без даты', cal.undated),
          if (cal.schedule.start != null)
            TextButton.icon(
              onPressed: () {
                final start = cal.schedule.start!;
                final today = DateUtils.dateOnly(DateTime.now());
                _addExpense(date: today.isBefore(start) ? today : DateUtils.addDaysToDate(start, -1));
              },
              icon: const Icon(Icons.add),
              label: const Text('Добавить предоплату'),
            ),
        ],
      ),
    );
  }

  Future<bool> _confirmPaymentRemoval(TripExpense e) => confirmDelete(context, e.label);

  Widget _buildExpenseTile(TripExpense e) {
    final link = _calendar.links[e.stopId];
    final lines = [
      if (e.city.isNotEmpty) e.city,
      if (e.note.isNotEmpty && e.note != e.label) e.note,
      if (e.dayLabel.isNotEmpty) e.dayLabel,
      if (e.stopId != null && link == null) 'Событие недоступно',
    ];
    final label = e.isRefund ? 'Возврат · ${e.label}' : e.label;
    return Dismissible(
      key: ValueKey('trip-expense-${e.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        color: AppColors.red.withValues(alpha: .12),
        child: Icon(Icons.delete_outline, color: AppColors.red),
      ),
      confirmDismiss: (_) => _confirmPaymentRemoval(e),
      onDismissed: (_) => context.read<TripRepository>().removeExpense(e),
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              onTap: () => _addExpense(initial: e),
              child: Container(
                constraints: const BoxConstraints(minHeight: 54),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: e.isRefund ? AppColors.green : AppColors.text,
                          ),
                        ),
                        if (!_hide)
                          Text(
                            e.isPaid ? formatCents(e.cents) : 'План',
                            style: AppText.number(16, color: e.isRefund ? AppColors.green : AppColors.text),
                          ),
                      ],
                    ),
                    if (lines.isNotEmpty)
                      Text(lines.join(' · '), style: TextStyle(fontSize: 13, color: AppColors.textDim)),
                    if (!_hide && (e.plannedAmount ?? 0) > 0)
                      Text(
                        'План · ${formatMoney(e.plannedAmount!)}',
                        style: TextStyle(color: AppColors.textDim, fontSize: 13),
                      ),
                  ],
                ),
              ),
            ),
            if (link != null)
              TextButton.icon(
                key: ValueKey('payment-event-${e.id}'),
                onPressed: () => _openStop(link),
                style: TextButton.styleFrom(alignment: Alignment.centerLeft, minimumSize: const Size(48, 48)),
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text('${_dayLabel(link.day)} · ${link.time} · ${link.title}'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _addExpense({DateTime? date, TripExpense? initial, TripStop? stop}) async {
    if (_hide && initial != null) {
      _notice('Покажи суммы, чтобы изменить платёж.');
      return;
    }
    final repo = context.read<TripRepository>();
    final owner = Organizer.user;
    final trip = _calendar.schedule.trip;
    final cities = initial == null ? repo.citiesOf(trip.id) : const <Trip>[];
    final initialDate = parseDate(initial?.date) ?? date ?? DateTime.now();
    final key = '$owner/${initial?.id}/${ymd(initialDate)}/${stop?.id}';
    // A masked screen must not restore or overwrite a draft containing money.
    final restored = !_hide && _drafts.containsKey(key);
    final draft = restored ? _drafts[key]! : _ExpenseDraft(initialDate, initial: initial, stop: stop);
    final choices = _calendar.links.values
        .whereType<TripStop>()
        .where((s) => RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(s.id))
        .toList();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => _TripExpenseSheet(
        draft: draft,
        cities: cities,
        local: LocalLedger.owns(trip.id),
        stops: choices,
        restored: restored,
        onSave: (cents, plan, cityId) async {
          if (owner != Organizer.user || !mounted || repo.tripById(trip.id) == null) {
            throw StateError('Профиль изменился. Открой поездку заново.');
          }
          final target = cityId ?? initial?.tripId ?? trip.id;
          final precise = LocalLedger.owns(target) ? cents : null;
          final day = TripExpense.withStop(initial?.day ?? '', draft.stopId);
          if (initial == null) {
            await repo.addExpense(
              target,
              amount: (cents / 100).round(),
              amountCents: precise,
              plannedAmount: plan,
              date: draft.date,
              day: day,
              category: draft.category.trim(),
              note: draft.note.trim(),
              city: cities.isEmpty ? draft.city.trim() : '',
            );
          } else {
            final latest = repo.expensesOf(initial.tripId).where((e) => e.id == initial.id).firstOrNull;
            if (latest == null || !mapEquals(latest.toJson(), initial.toJson())) {
              throw StateError('Платёж уже изменился. Открой его заново.');
            }
            await repo.updateExpense(
              initial,
              amount: (cents / 100).round(),
              amountCents: precise,
              plannedAmount: plan ?? (initial.plannedAmount == null ? null : 0),
              date: draft.date,
              day: day,
              category: draft.category.trim(),
              note: draft.note.trim(),
              city: draft.city.trim(),
            );
          }
        },
      ),
    );
    if (!mounted || owner != Organizer.user) return;
    if (result == null && draft.dirty && !_hide) {
      _drafts[key] = draft;
      _notice('Черновик остался в этой поездке до выхода.');
      return;
    }
    if (restored) _drafts.remove(key);
    if (result == 'delete' && initial != null) {
      await repo.removeExpense(initial);
    }
    if (result == 'saved' && initial == null) {
      _notice(draft.refund ? 'Возврат записан' : 'Записано');
    }
  }
}

class _ExpenseDraft {
  _ExpenseDraft(this.date, {this.initial, TripStop? stop}) {
    stopId = stop?.id ?? initial?.stopId;
  }
  final TripExpense? initial;
  DateTime date;
  bool dirty = false;
  String? stopId;
  int? cityId;
  late bool refund = initial?.isRefund ?? false;
  late String amount = initial?.isPaid == true ? editableMoney(initial!.cents.abs()) : '';
  late String planned = (initial?.plannedAmount ?? 0) > 0 ? '${initial!.plannedAmount}' : '';
  late String category = initial?.category ?? '', note = initial?.note ?? '', city = initial?.city ?? '';
}

class _TripExpenseSheet extends StatefulWidget {
  const _TripExpenseSheet({
    required this.draft,
    required this.cities,
    required this.local,
    required this.stops,
    required this.onSave,
    required this.restored,
  });
  final _ExpenseDraft draft;
  final List<Trip> cities;
  final List<TripStop> stops;
  final bool local, restored;
  final Future<void> Function(int, int?, int?) onSave;
  @override
  State<_TripExpenseSheet> createState() => _TripExpenseSheetState();
}

class _TripExpenseSheetState extends State<_TripExpenseSheet> {
  _ExpenseDraft get d => widget.draft;
  late final category = TextEditingController(text: d.category);
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    d.cityId ??= _city(d.date);
  }

  @override
  void dispose() {
    category.dispose();
    super.dispose();
  }

  int? _city(DateTime date) {
    final day = ymd(date);
    for (final c in widget.cities) {
      if (c.startDate != null && c.startDate!.compareTo(day) <= 0 && (c.endDate ?? c.startDate!).compareTo(day) >= 0) {
        return c.id;
      }
    }
    return widget.cities.firstOrNull?.id;
  }

  Future<void> _pickEvent() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView.builder(
          itemCount: widget.stops.length + 1,
          itemBuilder: (c, index) {
            if (index == 0) {
              return ListTile(title: const Text('Без привязки'), onTap: () => Navigator.pop(c, ''));
            }
            final stop = widget.stops[index - 1];
            return ListTile(
              key: ValueKey('choose-event-${stop.id}'),
              title: Text(stop.title),
              subtitle: Text('${_dayLabel(stop.day)} · ${stop.time}'),
              selected: d.stopId == stop.id,
              onTap: () => Navigator.pop(c, stop.id),
            );
          },
        ),
      ),
    );
    if (id != null && mounted) {
      setState(() {
        d.stopId = id.isEmpty ? null : id;
        d.dirty = true;
      });
    }
  }

  Future<void> _save() async {
    if (saving) return;
    final cents = d.amount.trim().isEmpty ? 0 : parseMoneyCents(d.amount);
    final plan = d.refund ? null : int.tryParse(d.planned.trim());
    if (cents == null || (!widget.local && cents % 100 != 0)) {
      setState(() => error = widget.local ? 'Проверь сумму' : 'Для этой поездки укажи целые рубли');
      return;
    }
    if (!d.refund && d.planned.trim().isNotEmpty && (plan == null || plan < 0)) {
      setState(() => error = 'План укажи в целых рублях');
      return;
    }
    if (cents <= 0 && (plan ?? 0) <= 0) {
      setState(() => error = d.refund ? 'Введи сумму возврата' : 'Укажи сумму или план');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onSave(d.refund ? -cents : cents, plan, d.cityId);
      if (mounted) Navigator.pop(context, 'saved');
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e is StateError ? e.message : 'Не удалось сохранить. Повтори попытку.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.stops.where((s) => s.id == d.stopId).firstOrNull;
    return _TripEditor(
      saving: saving,
      error: error,
      title: d.initial == null ? 'Трата в поездке' : 'Изменить трату',
      save: _save,
      saveLabel: d.initial == null ? 'Добавить' : 'Сохранить',
      cancel: () => Navigator.pop(context, 'cancel'),
      children: [
        if (widget.restored) const Text('Черновик'),
        TextFormField(
          key: const ValueKey('expense-value'),
          initialValue: d.amount,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: widget.local),
          decoration: InputDecoration(
            labelText: d.refund ? 'Сумма возврата, ₽' : 'Сумма, ₽',
            suffixText: widget.local ? null : 'целые ₽',
          ),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _save(),
          onChanged: (v) {
            d.amount = v;
            d.dirty = true;
          },
        ),
        Wrap(
          spacing: 10,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              key: const ValueKey('refund'),
              label: const Text('Возврат'),
              selected: d.refund,
              onSelected: (v) => setState(() {
                d.refund = v;
                d.dirty = true;
              }),
            ),
            TextButton.icon(
              key: const ValueKey('payment-date'),
              icon: const Icon(Icons.calendar_month_outlined, size: 19),
              label: Text('${d.refund ? "Возврат" : "Списание"} · ${ymd(d.date)}'),
              onPressed: () async {
                final date = await _pickTripDay(context, d.date);
                if (mounted && date != null) {
                  setState(() {
                    d.date = date;
                    d.dirty = true;
                    d.cityId = _city(date);
                  });
                }
              },
            ),
          ],
        ),
        if (widget.stops.isNotEmpty || d.stopId != null)
          OutlinedButton.icon(
            key: const ValueKey('choose-event'),
            onPressed: _pickEvent,
            icon: const Icon(Icons.link_rounded),
            label: Text(
              link != null
                  ? '${_dayLabel(link.day)} · ${link.time} · ${link.title}'
                  : d.stopId == null
                  ? 'Связать с событием'
                  : 'Событие недоступно · Изменить',
            ),
          ),
        Wrap(
          spacing: 6,
          children: [
            for (final item in const ['Жильё', 'Дорога', 'Еда', 'Развлечения', 'Транспорт', 'Покупки'])
              ChoiceChip(
                label: Text(item),
                selected: d.category == item,
                onSelected: (v) {
                  setState(() {
                    category.text = d.category = v ? item : '';
                    d.dirty = true;
                  });
                },
              ),
          ],
        ),
        TextField(
          controller: category,
          decoration: const InputDecoration(labelText: 'Категория'),
          onChanged: (v) => setState(() {
            d.category = v;
            d.dirty = true;
          }),
        ),
        if (!d.refund)
          TextFormField(
            key: const ValueKey('expense-plan'),
            initialValue: d.planned,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'План, ₽'),
            onChanged: (v) {
              d.planned = v;
              d.dirty = true;
            },
          ),
        if (widget.cities.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              for (final city in widget.cities)
                ChoiceChip(
                  label: Text(city.name),
                  selected: city.id == d.cityId,
                  onSelected: (_) => setState(() {
                    d.cityId = city.id;
                    d.dirty = true;
                  }),
                ),
            ],
          )
        else
          TextFormField(
            key: const ValueKey('payment-city'),
            initialValue: d.city,
            decoration: const InputDecoration(labelText: 'Город'),
            onChanged: (v) {
              d.city = v;
              d.dirty = true;
            },
          ),
        TextFormField(
          key: const ValueKey('payment-note'),
          initialValue: d.note,
          decoration: const InputDecoration(labelText: 'Комментарий'),
          onChanged: (v) {
            d.note = v;
            d.dirty = true;
          },
          onFieldSubmitted: (_) => _save(),
        ),
        if (d.initial != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Удалить платёж'),
            onPressed: () async {
              if (await confirmDelete(context, d.initial!.label) && context.mounted) {
                Navigator.pop(context, 'delete');
              }
            },
          ),
      ],
    );
  }
}

class _TripEditor extends StatelessWidget {
  const _TripEditor({
    required this.save,
    required this.saving,
    required this.title,
    required this.children,
    this.cancel,
    this.error,
    this.saveLabel = 'Сохранить',
  });
  final String title, saveLabel;
  final List<Widget> children;
  final VoidCallback? cancel;
  final VoidCallback save;
  final String? error;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !saving,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 14, 18, bottom + 10),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: AppText.display(21, height: 1.25)),
                      for (final child in children) ...[const SizedBox(height: 13), child],
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
              ),
              if (error != null)
                Flexible(
                  child: SingleChildScrollView(
                    child: Text(error!, style: TextStyle(color: AppColors.red)),
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Отмена',
                    onPressed: saving ? null : cancel ?? () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('trip-save'),
                      onPressed: saving ? null : save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 5),
                      ),
                      child: Text(saveLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
