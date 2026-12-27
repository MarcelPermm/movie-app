import '../core/local_store.dart';
import '../models/budget.dart';
import '../models/json.dart';
import '../models/trip.dart';
import 'budget_repository.dart';

/// Independent snapshots so opening an analysis never changes the month, the
/// write queue or the active repository's cache. No merchant data in a snapshot.
class BudgetHistory {
  BudgetHistory(this.repo, {DateTime? today, DateTime? through})
    : today = _date(today ?? DateTime.now()),
      user = repo.session.userId,
      anchor = through ?? repo.month,
      _opened = repo.month;

  final BudgetRepository repo;
  final int? user;
  final DateTime anchor, today, _opened;
  static DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);
  bool get current => user == repo.session.userId && repo.month == _opened;

  List<DateTime> get months => [for (int i = 2; i >= 0; i--) DateTime(anchor.year, anchor.month - i)];

  List<SpendMonth> cached() => current ? [for (final m in months) _summarize(m)] : [];

  Future<List<SpendMonth>> refresh() async {
    if (user == null || repo.pendingWrites > 0) return cached();
    Future<List<Map<String, dynamic>>?> get(String path, [DateTime? month]) async {
      if (!current) return null;
      try {
        final result = await repo.api.get(
          path,
          query: month == null ? null : {'year': '${month.year}', 'month': '${month.month}'},
        );
        if (result is! List) return null;
        return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } on Object {
        return null;
      }
    }

    final periods = months;
    final names = get('/budget/categories');
    final expenses = Future.wait([for (final m in periods) get('/budget/expenses', m)]);
    // The month endpoint filters by itinerary dates, missing advance
    // bookings for later trips. Fetch each paid trip once, in small batches.
    final events = await get('/trips');
    final ids = {
      for (final e in events ?? const <Map<String, dynamic>>[])
        if (asIntOrNull(e['actual_total']) != 0 && asInt(e['id']) > 0) asInt(e['id']),
    }.toList();
    final trips = <List<Map<String, dynamic>>?>[];
    for (var i = 0; i < ids.length && current; i += 4) {
      final batch = await Future.wait([for (final id in ids.skip(i).take(4)) get('/trips/$id/expenses')]);
      trips.addAll(batch);
      if (batch.every((t) => t == null)) break;
    }
    final regular = await expenses;
    final categories = (await names)?.map(BudgetCategory.fromJson).toList();
    if (!current) return [];
    if (repo.pendingWrites > 0) return cached();
    final travel = trips.nonNulls.expand((t) => t).map(TripExpense.fromJson).toList();
    return [
      for (final (i, m) in periods.indexed)
        _summarize(
          m,
          categories: categories,
          expenses: regular[i]?.map(Expense.fromJson),
          travel: travel,
          travelComplete: events != null && trips.length == ids.length && trips.every((t) => t != null),
        ),
    ];
  }

  SpendMonth _summarize(
    DateTime m, {
    List<BudgetCategory>? categories,
    Iterable<Expense>? expenses,
    List<TripExpense>? travel,
    bool travelComplete = false,
  }) {
    final ledger = repo.session.ledger;
    final key = '${m.year}-${m.month}';
    final saved = LocalStore.readList(repo.cacheKey('budget::expenses::$key'));
    final savedTrips = LocalStore.readList(repo.cacheKey('budget::trips::$key'));
    final labels = {
      for (final c in [...repo.categories, ...?categories]) c.id: c.name,
    };
    final period = ymd(m).substring(0, 7);
    final last = DateTime(m.year, m.month + 1, 0);
    final end = last.isAfter(today) ? today : last;
    final until = ymd(end);
    bool inside(String date) =>
        date.startsWith('$period-') &&
        date.compareTo(until) <= 0 &&
        date.length == 10 &&
        parseDate(date) != null &&
        ymd(parseDate(date)!) == date;
    final records = <SpendRecord>[];
    for (final e in [...(expenses ?? saved?.map(Expense.fromJson) ?? <Expense>[]), ...ledger.regular]) {
      if (inside(e.date) && e.cents > 0) {
        records.add((
          label: labels[e.categoryId] ?? 'Без категории',
          cents: e.cents,
          date: e.date,
          trip: false,
        ));
      }
    }
    final paid = <(int, int), TripExpense>{
      if (!travelComplete)
        for (final t in (savedTrips ?? const <Map<String, dynamic>>[]).map(TripSpending.fromJson))
          (t.tripId, t.expense.id): t.expense,
      for (final t in [...?travel, ...ledger.travel]) (t.tripId, t.id): t,
    };
    for (final e in paid.values) {
      if (inside(e.date) && e.isPaid) {
        records.add((label: 'Поездки', cents: e.cents, date: e.date, trip: true));
      }
    }
    final missing =
        (expenses == null && saved == null) || (!travelComplete && savedTrips == null) || ledger.readError;
    return SpendMonth(
      m,
      end,
      records,
      ledger.review.where((e) => inside(e.date)).length,
      missing: missing,
      offline: expenses == null || !travelComplete || categories == null,
      damaged: ledger.readError,
    );
  }
}

typedef SpendRecord = ({String label, int cents, String date, bool trip});

class SpendMonth {
  final DateTime start, end;
  final List<SpendRecord> records;
  final int held;
  final bool missing, offline, damaged;

  const SpendMonth(
    this.start,
    this.end,
    this.records,
    this.held, {
    this.missing = false,
    this.offline = false,
    this.damaged = false,
  });
  int get total => records.fold(0, (n, r) => n + r.cents);
}
