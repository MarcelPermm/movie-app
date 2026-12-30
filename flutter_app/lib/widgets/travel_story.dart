import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/local_store.dart';
import '../core/organizer.dart';
import '../models/json.dart';
import '../models/trip.dart';
import '../screens/trip_tools.dart';
import '../theme.dart';
import 'common.dart' show formatCents;
import 'task_bits.dart' show monthGenitive;
import 'trip_memory.dart';
import 'trip_postcard.dart';

/// A dated record of the itinerary, not evidence that a place was visited.
/// Finance is calculated only from booked rows, never from event links.
/// Unknown dates still contribute to totals. No diary, wallet or notes are read.
class TripChapters {
  TripChapters(this.trip, List<TripStop> stops, List<TripExpense> expenses, {Set<int> children = const {}}) {
    bool included(int id) => id == trip.id || (trip.isGroup && children.contains(id));
    final from = trip.startDate, to = trip.endDate;
    bool during(String key) => (from == null || key.compareTo(from) >= 0) && (to == null || key.compareTo(to) <= 0);
    for (final stop in stops) {
      if (!included(stop.tripId)) continue;
      (events[stop.day] ??= []).add(stop);
    }
    for (final list in events.values) {
      list.sort((a, b) => a.instant.compareTo(b.instant));
    }
    final seen = <(int, int)>{};
    for (final e in expenses) {
      if (!included(e.tripId) || !e.isPaid || !seen.add((e.tripId, e.id))) continue;
      net += e.cents;
      if (e.isRefund) refunds += e.cents;
      final dated = parseDate(e.date) != null;
      if (!dated) {
        if (!e.isRefund) undated += e.cents;
        continue;
      }
      if (!e.isRefund) {
        if (from != null && e.date.compareTo(from) < 0) {
          advance += e.cents;
        } else if (to != null && e.date.compareTo(to) > 0) {
          later += e.cents;
        } else {
          spent += e.cents;
        }
      }
      if (during(e.date)) (paid[e.date] ??= []).add(e);
    }
    dates = {...events.keys, ...paid.keys}.toList()..sort();
  }
  final Trip trip;
  final events = <String, List<TripStop>>{};
  final paid = <String, List<TripExpense>>{};
  late final List<String> dates;
  int net = 0, advance = 0, refunds = 0, spent = 0, later = 0, undated = 0;
  int daily(String date) => paid[date]?.fold<int>(0, (sum, row) => sum + row.cents) ?? 0;
  static String label(String date) {
    final d = parseDate(date);
    return d == null ? date : '${d.day} ${monthGenitive[d.month - 1]}';
  }
}

class TravelStoryButton extends StatelessWidget {
  const TravelStoryButton({
    super.key,
    required this.trip,
    required this.stops,
    required this.expenses,
    required this.hidden,
    this.children = const {},
    this.complete = true,
  });
  final Trip trip;
  final List<TripStop> stops;
  final List<TripExpense> expenses;
  final bool hidden;
  final Set<int> children;
  final bool complete;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      icon: const Icon(Icons.auto_stories_outlined),
      label: const Text('История поездки'),
      onPressed: () {
        final owner = Organizer.user;
        final book = TripChapters(trip, stops, complete ? expenses : const [], children: children);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _Story(chapters: book, hidden: hidden, owner: owner, complete: complete),
          ),
        );
      },
    ),
  );
}

class _Story extends StatefulWidget {
  const _Story({required this.chapters, required this.hidden, required this.owner, required this.complete});
  final TripChapters chapters;
  final bool hidden;
  final int? owner;
  final bool complete;
  @override
  State<_Story> createState() => _StoryState();
}

class _StoryState extends State<_Story> {
  final pages = PageController();
  TripChapters get book => widget.chapters;
  Trip get trip => book.trip;
  bool get hidden => widget.hidden || tripAmountsHidden;
  int index = 0;
  int get end => book.dates.length + 1;
  bool get quiet => MediaQuery.disableAnimationsOf(context);
  String heading(int i) => i == 0
      ? 'Обложка'
      : i == end
      ? 'Итоги'
      : TripChapters.label(book.dates[i - 1]);

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void go(int target) {
    if (!pages.hasClients || target < 0 || target > end) return;
    if (quiet || (target - index).abs() > 1) {
      pages.jumpToPage(target);
    } else {
      pages.animateToPage(target, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  Future<void> browse() async {
    final target = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => ListView.builder(
        itemCount: end + 1,
        itemBuilder: (c, i) => ListTile(
          selected: i == index,
          leading: Icon(
            i == 0
                ? Icons.landscape_outlined
                : i == end
                ? Icons.receipt_long_outlined
                : Icons.calendar_today_outlined,
          ),
          title: Text(heading(i)),
          onTap: () => Navigator.pop(c, i),
        ),
      ),
    );
    if (mounted && target != null) go(target);
  }

  Widget tag(String label) => Text(
    label,
    style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: .4),
  );

  Widget line(String name, int amount, {bool emphasize = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 16,
      runSpacing: 5,
      children: [
        Text(
          name,
          style: TextStyle(color: emphasize ? AppColors.text : AppColors.textDim, fontWeight: FontWeight.w500),
        ),
        Text(
          formatCents(amount),
          style: TextStyle(color: amount < 0 ? AppColors.green : AppColors.text, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  // A two-page album becomes one continuous chapter on a narrow screen.
  Widget spread(int page) {
    final isCover = page == 0;
    final summary = page == end;
    final sub = summary || isCover ? TripSchedule(trip, DateTime.now()).dates : trip.name;
    final title = isCover || summary ? trip.name : heading(page);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 748 && MediaQuery.textScalerOf(context).scale(14) < 22;
        final compact = box.maxWidth < 380 || MediaQuery.textScalerOf(context).scale(14) > 18;
        final inset = wide
            ? 32.0
            : compact
            ? 16.0
            : 22.0;
        final illustration = ClipRRect(
          borderRadius: BorderRadius.circular(wide ? AppRadius.medium : 0),
          child: SizedBox(
            width: double.infinity,
            height: wide
                ? (box.maxHeight * .42).clamp(196.0, 370.0)
                : (isCover ? box.maxWidth * .53 : box.maxWidth * .325).clamp(88.0, box.maxHeight < 500 ? 130.0 : 230.0),
            child: TripArt(destination: trip.name, tripId: trip.id, phase: TripPhase.past),
          ),
        );
        final coverPage = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            illustration,
            Padding(
              padding: EdgeInsets.fromLTRB(wide ? 0 : inset, wide ? 25 : 18, wide ? 0 : inset, wide ? 10 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: tag(
                          isCover
                              ? 'ДНЕВНИК МАРШРУТА'
                              : summary
                              ? 'ИТОГИ ПОЕЗДКИ'
                              : 'ГЛАВА ${page.toString().padLeft(2, "0")}',
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 10),
                        Text('${page + 1} / ${end + 1}', style: TextStyle(fontSize: 13, color: AppColors.textDim)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: AppText.display(
                      wide
                          ? 52
                          : compact
                          ? 32
                          : 39,
                      height: 1.12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(sub, style: TextStyle(fontSize: 16, color: AppColors.textDim, height: 1.4)),
                  if (summary && book.events.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('Дней с событиями в плане · ${book.events.length}'),
                    ),
                ],
              ),
            ),
          ],
        );
        final details = isCover
            ? cover()
            : summary
            ? totals()
            : day(book.dates[page - 1]);
        return SingleChildScrollView(
          key: PageStorageKey('chapter-${trip.id}-$page'),
          padding: EdgeInsets.only(top: wide ? 26 : 0, bottom: 24, left: wide ? inset : 0, right: wide ? inset : 0),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: coverPage),
                    SizedBox(width: inset * 1.5),
                    Expanded(
                      child: Padding(padding: const EdgeInsets.only(top: 14), child: details),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    coverPage,
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      child: details,
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget cover() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(book.dates.isEmpty ? 'Здесь появятся главы' : 'По дням', style: AppText.display(27)),
      const SizedBox(height: 10),
      if (book.dates.isEmpty)
        const Text('События и платежи с датами появятся здесь, когда ты добавишь их в поездку.')
      else ...[
        for (int i = 0; i < book.dates.length && i < 4; i++)
          ListTile(
            minLeadingWidth: 24,
            leading: Text((i + 1).toString().padLeft(2, '0'), style: AppText.number(18, color: AppColors.gold)),
            contentPadding: EdgeInsets.zero,
            title: Text(heading(i + 1), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
              book.events[book.dates[i]]?.first.title ?? 'Платежи за день',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.arrow_forward_rounded),
            onTap: () => go(i + 1),
          ),
        if (book.dates.length > 4) TextButton(onPressed: browse, child: const Text('Все главы')),
      ],
      OutlinedButton.icon(
        onPressed: () => go(end),
        icon: const Icon(Icons.receipt_long_outlined),
        label: const Text('Итоги поездки'),
      ),
    ],
  );
  Widget day(String key) {
    final stops = book.events[key] ?? const <TripStop>[];
    final paid = book.paid[key] ?? const <TripExpense>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stops.isNotEmpty) ...[
          const Divider(),
          tag('В ПЛАНЕ'),
          for (final s in stops)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.time, style: AppText.number(17, color: AppColors.gold)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        if (s.address.isNotEmpty) Text(s.address, style: TextStyle(color: AppColors.textDim)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (paid.isNotEmpty) ...[
          const Divider(),
          if (hidden)
            const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Суммы скрыты'))
          else ...[
            for (final p in paid)
              line(
                p.note.isNotEmpty
                    ? p.note
                    : p.category.isNotEmpty
                    ? p.category
                    : p.isRefund
                    ? 'Возврат'
                    : 'Оплата',
                p.cents,
              ),
            line('За день', book.daily(key), emphasize: true),
          ],
        ],
        const SizedBox(height: 20),
        TripMemory(tripId: trip.id, day: key),
      ],
    );
  }

  Widget totals() {
    final plan = trip.plannedTotal * 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hidden)
          const Text('Суммы скрыты')
        else if (!widget.complete)
          const Text('Ещё нет полного списка платежей. Обнови поездку, когда появится связь, и снова открой историю.')
        else if (book.spent == 0 && book.advance == 0 && book.later == 0 && book.undated == 0 && book.refunds == 0)
          const Text('Платежей в этой поездке пока нет.')
        else ...[
          Text(formatCents(book.net), style: AppText.number(34, color: AppColors.gold)),
          const SizedBox(height: 8),
          Text('С учётом возвратов', style: TextStyle(color: AppColors.textDim)),
          const SizedBox(height: 20),
          if (book.advance > 0) line('До поездки', book.advance),
          if (book.spent > 0) line('Во время поездки', book.spent),
          if (book.later > 0) line('После поездки', book.later),
          if (book.undated > 0) line('Без даты', book.undated),
          if (book.refunds < 0) line('Возвраты', book.refunds),
        ],
        if (!hidden && widget.complete && plan > 0 && !trip.isGroup) ...[
          const Divider(),
          line('Бюджет', plan),
          if (book.net > 0) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (book.net / plan).clamp(0.0, 1.0),
              minHeight: 7,
              color: book.net > plan ? AppColors.red : AppColors.gold,
              backgroundColor: AppColors.text.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(4),
              semanticsLabel: 'Доля бюджета',
              semanticsValue: '${(100 * book.net / plan).round()}%',
            ),
            const SizedBox(height: 10),
          ],
          if (book.net != 0)
            line(book.net > plan ? 'Сверх плана' : 'Остаток', (plan - book.net).abs(), emphasize: true),
        ],
        const SizedBox(height: 24),
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('С начала'),
          onPressed: () => go(0),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([LocalStore.ownerChanged, Organizer.watch]),
    builder: (context, _) {
      if (widget.owner != Organizer.user) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('Профиль изменился')),
        );
      }
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(index - 1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(index + 1),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(
              leading: const CloseButton(),
              title: Text('История поездки', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.display(20)),
              actions: [
                IconButton(
                  onPressed: browse,
                  icon: const Icon(Icons.format_list_bulleted_rounded),
                  tooltip: 'Все главы',
                ),
              ],
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1190),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 5, 20, 0),
                        child: LinearProgressIndicator(
                          value: (index + 1) / (end + 1),
                          color: AppColors.gold,
                          backgroundColor: AppColors.surfaceHigh,
                          semanticsLabel: 'Страница ${index + 1} из ${end + 1}',
                        ),
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: pages,
                          itemCount: end + 1,
                          onPageChanged: (i) => setState(() => index = i),
                          itemBuilder: (context, i) => spread(i),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: index == 0 ? null : () => go(index - 1),
                              tooltip: 'Предыдущая глава',
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  heading(index),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            FilledButton(
                              onPressed: index == end ? () => Navigator.pop(context) : () => go(index + 1),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(52, 48),
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              child: Icon(
                                index == end ? Icons.done : Icons.arrow_forward,
                                semanticLabel: index == end ? 'Закрыть историю' : 'Следующая глава',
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
        ),
      );
    },
  );
}
