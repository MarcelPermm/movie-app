part of 'trip_detail_screen.dart';

String _zone(int? offset) {
  if (offset == null) return 'Время устройства';
  final hours = (offset.abs() ~/ 60).toString().padLeft(2, '0');
  final minutes = (offset.abs() % 60).toString().padLeft(2, '0');
  return 'UTC${offset < 0 ? "−" : "+"}$hours:$minutes';
}

class _Readiness extends StatelessWidget {
  const _Readiness(this.trip, {required this.onPacking});
  final Trip trip;
  final VoidCallback onPacking;

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<NotebookRepository?>();
    final id = Organizer.travel['packing-${trip.id}'];
    final list = repo?.lists.where((e) => e.id == id).firstOrNull;
    final items = list == null ? null : repo!.itemsOf(list.id);
    final left = items?.where((item) => !item.done).map((item) => item.title).toList();
    return ListTile(
      key: const ValueKey('trip-readiness'),
      contentPadding: EdgeInsets.zero,
      title: Text(list == null ? 'Список вещей' : 'Собрано ${repo!.doneCountOf(list.id)} из ${items!.length}'),
      subtitle: Text(
        left == null
            ? 'Привязать список из тетради'
            : left.isEmpty
            ? (items!.isEmpty ? 'Добавить вещи' : 'Всё собрано')
            : 'Осталось взять · ${left.take(3).join(", ")}',
      ),
      leading: items == null || items.isEmpty
          ? Icon(Icons.checklist_rounded, size: 29, color: AppColors.gold)
          : ExcludeSemantics(
              child: SizedBox.square(
                dimension: 36,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: repo!.doneCountOf(list!.id) / items.length,
                      color: AppColors.green,
                      backgroundColor: AppColors.border,
                      strokeWidth: 3,
                    ),
                    Icon(left!.isEmpty ? Icons.done_rounded : Icons.luggage_outlined, size: 20, color: AppColors.green),
                  ],
                ),
              ),
            ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onPacking,
    );
  }
}

class _Address extends StatelessWidget {
  const _Address(this.address, {this.map = false});
  final String address;
  final bool map;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (!map) ...[Icon(Icons.place_outlined, color: AppColors.gold, size: 19), const SizedBox(width: 8)],
      Expanded(
        child: Text(
          address,
          style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600, height: 1.4),
        ),
      ),
      IconButton(
        tooltip: 'Скопировать адрес',
        icon: const Icon(Icons.copy_outlined, size: 19),
        onPressed: () async {
          try {
            await Clipboard.setData(ClipboardData(text: address));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Адрес скопирован')));
            }
          } catch (_) {
            if (context.mounted) {
              await showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Адрес'),
                  content: SelectableText(address),
                  actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть'))],
                ),
              );
            }
          }
        },
      ),
      if (map)
        IconButton(
          tooltip: 'Открыть адрес в Google Картах',
          icon: const Icon(Icons.map_outlined),
          onPressed: () async {
            var ok = false;
            try {
              ok = await launchUrl(
                Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': address}),
                mode: LaunchMode.externalApplication,
              );
            } catch (_) {
              /* The address remains usable without an external app. */
            }
            if (!ok && context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Карта недоступна. Адрес можно скопировать.')));
            }
          },
        ),
    ],
  );
}

String _interval(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return [if (hours > 0) '$hours ч', if (rest > 0) '$rest мин'].join(' ');
}

class _RoutePoint extends StatelessWidget {
  const _RoutePoint(
    this.stop, {
    required this.current,
    required this.linked,
    required this.onTap,
    required this.before,
    required this.after,
    required this.wide,
  });
  final TripStop stop;
  final TripStop? before, after;
  final int linked;
  final bool current, wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Use elapsed time between starts. A change of time zone can reverse
      // the order of local labels, and a stop has no known duration.
      final first = before == null;
      final gap = after?.instant.difference(stop.instant).inMinutes ?? 0;
      final implicitZone = stop.offset == null && (before?.offset != null || after?.offset != null);
      final zone = implicitZone
          ? 'Устройство · ${_zone(stop.instant.toLocal().timeZoneOffset.inMinutes)}'
          : stop.offset == null
          ? null
          : _zone(stop.offset);
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final stacked = box.maxWidth < scale * 268;
      final clockSize = wide ? 22.0 : 17.0;
      final x = stacked ? 10.0 : (wide ? 90.0 : 66.0) * scale;
      final gutter = wide ? 24.0 : 17.0;
      final top = wide ? 15.0 : 10.0;
      final nodeY = top + MediaQuery.textScalerOf(context).scale(clockSize) * .62;
      final stamp = Text(
        stop.time,
        style: AppText.number(clockSize, color: current ? AppColors.gold : AppColors.text).copyWith(height: 1.24),
      );
      final summary = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (stacked) stamp,
          Text(
            stop.title,
            style: TextStyle(
              fontSize: wide ? 20 : 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
              height: 1.32,
            ),
          ),
          if (!current && stop.address.isNotEmpty) Text(stop.address, style: TextStyle(color: AppColors.textDim)),
          if (current || zone != null || linked > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 10,
                runSpacing: 3,
                children: [
                  if (current)
                    Text(
                      'Дальше',
                      style: TextStyle(color: AppColors.goldDim, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  if (zone != null) Text(zone, style: TextStyle(fontSize: 13, color: AppColors.textDim)),
                  if (linked > 0) Text('Платежи · $linked', style: TextStyle(fontSize: 13, color: AppColors.textDim)),
                ],
              ),
            ),
        ],
      );
      return Stack(
        children: [
          if (!first || after != null)
            Positioned(
              left: x - 1,
              top: first ? nodeY : 0,
              bottom: after != null ? 0 : null,
              height: after == null ? nodeY : null,
              width: 2,
              child: ColoredBox(color: AppColors.border),
            ),
          Positioned(
            left: x - 10,
            top: nodeY - 10,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: current ? AppColors.goldWash(.23) : AppColors.bg,
              ),
              alignment: Alignment.center,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: current ? AppColors.gold : AppColors.textDim, width: 2),
                  color: current ? AppColors.gold : AppColors.bg,
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                key: ValueKey('event-${stop.id}'),
                onTap: onTap,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 50),
                  padding: EdgeInsets.symmetric(vertical: top),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!stacked) SizedBox(width: x - 10, child: stamp),
                      SizedBox(width: gutter + 10),
                      Expanded(child: summary),
                      Icon(Icons.chevron_right_rounded, color: AppColors.textDim, size: 21),
                    ],
                  ),
                ),
              ),
              if (gap > 0)
                Padding(
                  padding: EdgeInsets.only(
                    left: x + gutter,
                    top: (gap / 90).clamp(0.0, wide ? 13.0 : 4.0),
                    bottom: (gap / 90).clamp(0.0, wide ? 13.0 : 4.0),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule_rounded, color: AppColors.textDim, size: 14),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _interval(gap),
                          key: ValueKey('gap-${stop.id}'),
                          semanticsLabel: 'Между событиями ${_interval(gap)}',
                          style: TextStyle(fontSize: 12, color: AppColors.textDim),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

extension _TripEvents on _TripDetailScreenState {
  Future<void> _openStop(TripStop stop) async {
    final owner = Organizer.user;
    final rows = _calendar.related[stop.id] ?? const <TripExpense>[];
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_dayLabel(stop.day)} · ${stop.time}',
                      style: AppText.number(18, color: AppColors.gold),
                    ),
                  ),
                  IconButton(tooltip: 'Закрыть', onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
                ],
              ),
              Text(stop.title, style: AppText.display(26, height: 1.22)),
              Text(_zone(stop.offset), style: TextStyle(color: AppColors.textDim)),
              if (stop.address.isNotEmpty) _Address(stop.address, map: true),
              const Divider(height: 24),
              for (final e in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text([e.label, if (!_hide) formatCents(e.cents)].join(' · ')),
                  subtitle: Text(
                    '${e.isRefund
                        ? "Возврат"
                        : e.isPaid
                        ? "Списание"
                        : "План"} · ${_dayLabel(e.date)}',
                  ),
                  onTap: () => Navigator.pop(c, 'pay-${e.id}'),
                ),
              if (_calendar.links[stop.id] != null)
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(c, 'new'),
                  icon: const Icon(Icons.add),
                  label: const Text('Записать трату к событию'),
                ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(c, 'edit'),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Изменить событие'),
                  ),
                  IconButton(
                    tooltip: 'Удалить событие',
                    onPressed: () => Navigator.pop(c, 'remove'),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || owner != Organizer.user || action == null) return;
    if (action == 'edit') return _editStop(stop.day, stop);
    if (action == 'new') return _addExpense(date: DateTime.now(), stop: stop);
    if (action == 'remove') {
      if (await confirmDelete(context, '${stop.title}${rows.isNotEmpty ? " · Платежи останутся в поездке" : ""}') &&
          mounted &&
          owner == Organizer.user &&
          _unchanged(stop)) {
        try {
          await Organizer.update({stop.source!: null, stop.detailsKey: null});
        } catch (_) {
          _notice('Событие не удалено. Повтори попытку.');
        }
      }
      return;
    }
    final payment = rows.where((e) => action == 'pay-${e.id}').firstOrNull;
    if (payment != null) await _addExpense(initial: payment);
  }

  bool _unchanged(TripStop stop) {
    final current = TripStop.read([stop.tripId]).where((e) => e.source == stop.source).firstOrNull;
    return current != null &&
        stop.title == current.title &&
        stop.offset == current.offset &&
        stop.address == current.address;
  }

  Future<void> _editStop(String day, [TripStop? existing]) async {
    final owner = Organizer.user;
    final result = await showModalBottomSheet<TripStop>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _EventForm(
        tripId: widget.tripId,
        day: day,
        existing: existing,
        onSave: (stop) async {
          if (owner == null || owner != Organizer.user) {
            throw StateError('Профиль изменился. Открой поездку заново.');
          }
          if (existing != null && !_unchanged(existing)) {
            throw StateError('Запись уже изменилась. Открой её заново.');
          }
          await Organizer.update(stop.changes(replacing: existing));
        },
      ),
    );
    if (result != null && mounted && owner == Organizer.user) {
      _show(0, day: result.day);
    }
  }
}

class _EventForm extends StatefulWidget {
  const _EventForm({required this.tripId, required this.day, required this.onSave, this.existing});
  final int tripId;
  final String day;
  final TripStop? existing;
  final Future<void> Function(TripStop) onSave;
  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<_EventForm> {
  late final name = TextEditingController(text: widget.existing?.title);
  late final address = TextEditingController(text: widget.existing?.address);
  late DateTime day = parseDate(widget.day)!;
  late TimeOfDay time = widget.existing == null ? TimeOfDay.now() : TimeOfDay.fromDateTime(widget.existing!.wall);
  late int? offset = widget.existing == null ? day.timeZoneOffset.inMinutes : widget.existing!.offset;
  String? error;
  bool saving = false;
  @override
  void dispose() {
    name.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Назови событие');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final old = widget.existing;
    final stop = TripStop(
      old?.tripId ?? widget.tripId,
      old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      DateTime.utc(day.year, day.month, day.day, time.hour, time.minute),
      name.text.trim(),
      address: address.text.trim(),
      offset: offset,
    );
    try {
      await widget.onSave(stop);
      if (mounted) Navigator.pop(context, stop);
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
  Widget build(BuildContext context) => _TripEditor(
    saving: saving,
    error: error,
    save: save,
    title: widget.existing == null ? 'Событие или бронь' : 'Изменить событие',
    children: [
      TextField(
        key: const ValueKey('event-name'),
        controller: name,
        autofocus: true,
        maxLines: null,
        decoration: const InputDecoration(labelText: 'Название'),
        textInputAction: TextInputAction.next,
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('event-date'),
            icon: const Icon(Icons.today_outlined),
            label: Text(ymd(day)),
            onPressed: () async {
              final date = await _pickTripDay(context, day);
              if (mounted && date != null) setState(() => day = date);
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text(time.format(context)),
            onPressed: () async {
              final result = await showTimePicker(context: context, initialTime: time);
              if (mounted && result != null) setState(() => time = result);
            },
          ),
        ],
      ),
      TextField(
        controller: address,
        key: const ValueKey('event-address'),
        maxLines: null,
        decoration: const InputDecoration(labelText: 'Адрес', hintText: 'По желанию'),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => save(),
      ),
      DropdownButtonFormField<int>(
        key: const ValueKey('event-zone'),
        initialValue: offset,
        isExpanded: true,
        menuMaxHeight: 300,
        decoration: const InputDecoration(labelText: 'Часовой пояс'),
        hint: const Text('Время устройства'),
        items: [
          for (int i = -720; i <= 840; i += 15)
            if (i % 60 == 0 || i % 60 == 30 || i % 60 == 45 || i == offset)
              DropdownMenuItem(value: i, child: Text(_zone(i))),
        ],
        onChanged: (v) => setState(() => offset = v),
      ),
      const Text('Укажи время и смещение UTC в месте события. День списания можно выбрать отдельно.'),
    ],
  );
}
