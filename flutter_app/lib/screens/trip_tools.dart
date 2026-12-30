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

// Shared by the list and the detail, including deep links from Today.
bool _guestHidden = false;
bool get tripAmountsHidden {
  if (Organizer.user == null) return _guestHidden;
  final doc = Organizer.travel;
  return (doc['tripPrivacy'] ?? doc['privacy']) == true;
}

Future<void> setTripAmountsHidden(bool hidden) async {
  if (Organizer.user == null) {
    _guestHidden = hidden;
    Organizer.change.value++;
  } else {
    await Organizer.set('tripPrivacy', hidden);
  }
}

/// The timestamp in the existing V6 key is wall time at the destination.
/// UTC here is a calendar container. Only [instant] applies the chosen offset.
class TripStop {
  const TripStop(this.tripId, this.id, this.wall, this.title, {this.address = '', this.offset, this.source});
  final int tripId;
  final String id, title, address;
  final DateTime wall;
  final int? offset;
  final String? source;
  String get day => ymd(wall);
  String get time => wall.toIso8601String().substring(11, 16);
  String get key => 'stop-$tripId/${day}T$time/$id';
  String get detailsKey => 'stopDetails-$tripId/$id';
  DateTime get instant => offset == null
      ? DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute).toUtc()
      : wall.subtract(Duration(minutes: offset!));

  static List<TripStop> read(Iterable<int> trips, {Map<String, dynamic>? data}) {
    final doc = data ?? Organizer.travel;
    final owners = trips.toSet();
    final stops = <TripStop>[];
    for (final field in doc.entries) {
      if (!field.key.startsWith('stop-') || field.value is! String) continue;
      final parts = field.key.substring(5).split('/');
      if (parts.length < 3 || parts[1].length < 16 || parts[2].isEmpty) continue;
      final tripId = int.tryParse(parts.first);
      if (tripId == null || !owners.contains(tripId)) continue;
      final stamp = parts[1].substring(0, 16);
      final wall = DateTime.tryParse('${stamp}Z');
      if (wall == null || wall.toIso8601String().substring(0, 16) != stamp) continue;
      final id = parts[2];
      final extra = doc['stopDetails-$tripId/$id'];
      final offset = extra is Map ? extra['offset'] : null;
      stops.add(
        TripStop(
          tripId,
          id,
          wall,
          field.value as String,
          source: field.key,
          address: extra is Map && extra['address'] is String ? extra['address'] as String : '',
          offset: offset is int && offset >= -720 && offset <= 840 ? offset : null,
        ),
      );
    }
    return stops..sort((a, b) => a.instant.compareTo(b.instant));
  }

  static TripStop? next(Iterable<TripStop> stops, DateTime now) {
    final minute = now.subtract(
      Duration(seconds: now.second, milliseconds: now.millisecond, microseconds: now.microsecond),
    );
    return stops.where((e) => !e.instant.isBefore(minute)).firstOrNull;
  }

  Map<String, dynamic> changes({TripStop? replacing}) => {
    if (replacing?.source != null && replacing!.source != key) replacing.source!: null,
    key: title,
    detailsKey: {if (address.isNotEmpty) 'address': address, if (offset != null) 'offset': offset},
  };
}

String? nextStop(Trip trip, {DateTime? now, Map<String, dynamic>? data, List<Trip> cities = const []}) {
  final time = now ?? DateTime.now();
  final stop = TripStop.next(TripStop.read([trip.id, for (final city in cities) city.id], data: data), time);
  if (stop == null) return null;
  final date = stop.wall;
  final today = stop.offset == null ? time : time.toUtc().add(Duration(minutes: stop.offset!));
  final when = DateUtils.isSameDay(today, date) ? 'Сегодня' : '${date.day} ${monthGenitive[date.month - 1]}';
  return '$when · ${stop.time} · ${stop.title}';
}

class TripPacking extends StatelessWidget {
  final Trip trip;
  const TripPacking(this.trip, {super.key});

  @override
  Widget build(BuildContext context) {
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
            if (Organizer.travel[field] != null)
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
    final list = repo.lists.where((l) => l.id == Organizer.travel[field]).firstOrNull;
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
