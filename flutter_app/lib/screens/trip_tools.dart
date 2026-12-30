import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/organizer.dart';
import '../core/local_ledger.dart';
import '../data/notebook_repository.dart';
import '../models/trip.dart';
import '../models/json.dart';
import '../widgets/common.dart';
import '../widgets/task_bits.dart' show monthGenitive;
import '../widgets/trip_cover.dart';
import '../academy/academy_screen.dart';
import '../theme.dart';
import '../widgets/planner.dart';
import 'offline_screen.dart';

List<MapEntry<String, String>> stopsFor(Trip trip, {Map<String, dynamic>? data}) {
  final prefix = 'stop-${trip.id}/';
  final result = <MapEntry<String, String>>[];
  for (final e in (data ?? Organizer.data).entries) {
    if (e.key.startsWith(prefix) &&
        e.value is String &&
        e.key.split('/')[1].length >= 16 &&
        DateTime.tryParse(e.key.substring(prefix.length).split('/').first) != null) {
      result.add(MapEntry(e.key, e.value as String));
    }
  }
  return result..sort((a, b) => a.key.compareTo(b.key));
}

DateTime _when(String key) => DateTime.parse(key.split('/')[1]);
String? nextStop(Trip trip, {DateTime? now, Map<String, dynamic>? data}) {
  final time = now ?? DateTime.now();
  for (final e in stopsFor(trip, data: data)) {
    final date = _when(e.key);
    if (date.isBefore(time.subtract(const Duration(minutes: 1)))) continue;
    final when = DateUtils.isSameDay(time, date) ? 'Сегодня' : '${date.day} ${monthGenitive[date.month - 1]}';
    return '$when · ${e.key.split('/')[1].substring(11, 16)} · ${e.value}';
  }
  return null;
}

class TripTools extends StatelessWidget {
  final Trip trip;
  final bool packing;
  final String? focus;
  final ValueChanged<String>? onDay;
  const TripTools(this.trip, {super.key, this.packing = false, this.onDay, this.focus});
  Future<void> _edit(BuildContext context, [MapEntry<String, String>? existing]) async {
    final owner = Organizer.user;
    final now = DateTime.now();
    final start = parseDate(trip.startDate) ?? now;
    final end = parseDate(trip.endDate) ?? start;
    final when = existing != null
        ? _when(existing.key)
        : focus != null
        ? parseDate(focus) ?? start
        : now.isAfter(start) && now.isBefore(end)
        ? now
        : start;
    final date = await showDatePicker(
      context: context,
      helpText: 'День маршрута',
      initialDate: when,
      firstDate: DateTime(when.year - 10),
      lastDate: DateTime(when.year + 10, 12, 31),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: existing != null ? TimeOfDay.fromDateTime(when) : const TimeOfDay(hour: 12, minute: 0),
    );
    if (time == null || !context.mounted) return;
    final name = await promptText(
      context,
      title: 'Событие или бронь',
      hint: 'Например, заселение в отель',
      initial: existing?.value ?? '',
      confirmLabel: 'Сохранить',
    );
    if (name == null || name.trim().isEmpty || owner != Organizer.user) return;
    final stamp = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).toIso8601String().substring(0, 16);
    await Organizer.update({
      if (existing != null) existing.key: null,
      'stop-${trip.id}/$stamp/${DateTime.now().microsecondsSinceEpoch}': name.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final events = stopsFor(trip);
    final next = nextStop(trip);
    final dates = <String, List<MapEntry<String, String>>>{};
    for (final e in events) {
      (dates[ymd(_when(e.key))] ??= []).add(e);
    }
    if (focus != null && parseDate(focus) != null) {
      dates.putIfAbsent(focus!, () => []);
    }
    final days = dates.keys.toList()..sort();
    if (packing) {
      return PlannerPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Сборы в дорогу', style: AppText.display(22)),
            const SizedBox(height: 8),
            _Packing(trip),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.translate, color: AppColors.gold),
              title: const Text('Язык в дороге'),
              onTap: () => openTravelCourse(context, trip),
            ),
            if (!kIsWeb)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.download_done, color: AppColors.gold),
                title: const Text('Видео на этом устройстве'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OfflineScreen())),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.photo_outlined, color: AppColors.gold),
              title: const Text('Выбрать обложку'),
              onTap: () => chooseCover(context, trip),
            ),
            if (LocalLedger.owns(trip.id))
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.cloud_outlined),
                title: Text('Поездка из выписки'),
                subtitle: Text('Города для таких поездок указываются в самих тратах.'),
              ),
          ],
        ),
      );
    }
    return PlannerPanel(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('План поездки', style: AppText.display(22))),
              IconButton(
                tooltip: 'Добавить событие или бронь',
                onPressed: () => _edit(context),
                icon: Icon(Icons.add_alarm_outlined, color: AppColors.gold),
              ),
            ],
          ),
          if (next != null) Text(next, style: TextStyle(color: AppColors.gold)),
          if (days.isEmpty)
            Text(
              'Добавь время выезда, бронь или место, куда хочешь зайти.',
              style: TextStyle(color: AppColors.textDim, fontSize: 14),
            ),
          for (final day in days) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${parseDate(day)!.day} ${monthGenitive[parseDate(day)!.month - 1]}',
                    style: AppText.display(17, color: focus == day ? AppColors.gold : AppColors.text),
                  ),
                ),
                if (onDay != null)
                  TextButton.icon(
                    onPressed: () => onDay!(day),
                    icon: const Icon(Icons.account_balance_wallet_outlined, size: 15),
                    label: const Text('Траты'),
                  ),
              ],
            ),
            for (final e in dates[day]!)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text(
                  e.key.split('/')[1].substring(11, 16),
                  style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700),
                ),
                title: Text(e.value),
                onTap: () => _edit(context, e),
                trailing: IconButton(
                  tooltip: 'Удалить событие',
                  onPressed: () async {
                    final user = Organizer.user;
                    if (await allowRemoval(context, e.value) && user == Organizer.user) {
                      await Organizer.set(e.key, null);
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 19),
                ),
              ),
            if (dates[day]!.isEmpty) Text('Событий пока нет', style: TextStyle(color: AppColors.textDim)),
          ],
          TextButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Событие или бронь'),
          ),
        ],
      ),
    );
  }
}

class _Packing extends StatefulWidget {
  final Trip trip;
  const _Packing(this.trip);
  @override
  State<_Packing> createState() => _PackingState();
}

class _PackingState extends State<_Packing> {
  String get field => 'packing-${widget.trip.id}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotebookRepository?>()?.load();
    });
  }

  Future<void> _pick(NotebookRepository repo) async {
    final user = Organizer.user;
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final list in repo.lists.where((l) => l.id > 0))
              ListTile(title: Text(list.name), onTap: () => Navigator.pop(c, list.id)),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Создать список в тетради'),
              onTap: () => Navigator.pop(c, 0),
            ),
            if (Organizer.data[field] != null)
              ListTile(title: const Text('Отвязать список'), onTap: () => Navigator.pop(c, -1)),
          ],
        ),
      ),
    );
    if (selected == null || !mounted || user != Organizer.user) return;
    int? id = selected;
    if (selected == 0) {
      final was = repo.lists.map((e) => e.id).toSet();
      final title = 'В дорогу · ${widget.trip.name}';
      await repo.addList(title);
      id = repo.lists.where((e) => e.name == title && e.id > 0 && !was.contains(e.id)).firstOrNull?.id;
      if (id == null) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Подключись к сети и выбери список из тетради.')));
        }
        return;
      }
    }
    if (user == Organizer.user) await Organizer.set(field, id == -1 ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<NotebookRepository?>();
    if (repo == null) return const SizedBox.shrink();
    final list = repo.lists.where((l) => l.id == Organizer.data[field]).firstOrNull;
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.checklist),
          title: Text(list?.name ?? 'Привязать список вещей'),
          subtitle: Text(
            list == null
                ? 'Из тетради'
                : 'Собрано ${repo.doneCountOf(list.id)} из ${repo.itemsOf(list.id).length}',
          ),
          onTap: () => _pick(repo),
        ),
        if (list != null) ...[
          if (repo.itemsOf(list.id).isNotEmpty)
            LinearProgressIndicator(
              value: repo.doneCountOf(list.id) / repo.itemsOf(list.id).length,
              color: AppColors.green,
              backgroundColor: AppColors.border,
              minHeight: 5,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          for (final row in repo.itemsOf(list.id))
            CheckboxListTile(value: row.done, title: Text(row.title), onChanged: (_) => repo.toggleItem(row)),
          TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Добавить вещь'),
            onPressed: () async {
              final name = await promptText(context, title: 'Что взять с собой?');
              if (name != null && mounted) await repo.addItem(list.id, name);
            },
          ),
        ],
      ],
    );
  }
}
