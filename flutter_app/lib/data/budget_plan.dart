import 'dart:math' as math;
import '../models/budget.dart';
import '../models/json.dart';
import '../models/trip.dart';
import 'budget_analysis.dart';
import 'budget_history.dart';
import 'budget_limits.dart';
import 'budget_repository.dart';

DateTime nextBudgetMonth(DateTime now) => DateTime(now.year, now.month + 1);

/// Leave trip budgets with their own planner. They consume income once.
Future<({int rubles, bool offline})> upcomingTrips(
  BudgetRepository repo,
  DateTime target, {
  bool cachedOnly = false,
}) async {
  final key = repo.cacheKey('budget::events::${target.year}-${target.month}');
  final user = repo.session.userId;
  final prefix = ymd(target).substring(0, 7);
  final local = repo.session.ledger.trips.where((t) => (t.startDate ?? '').startsWith(prefix)).toList();
  var events = repo.readCache(key).map(Trip.fromJson).toList();
  bool offline = true;
  if (!cachedOnly && user != null && repo.pendingWrites == 0) {
    try {
      final data = await repo.api.get(
        '/budget/events',
        query: {'year': '${target.year}', 'month': '${target.month}'},
      );
      if (data is List && repo.session.userId == user) {
        events = data.map((e) => Trip.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        offline = false;
      }
    } on Object {
      // Keep available snapshots and show the offline notice.
    }
  }
  final lines = buildTripLines(events: [...events, ...local], spending: const [], month: target);
  return (rubles: lines.fold<int>(0, (n, t) => n + t.plan), offline: offline);
}

class PlanCategory {
  final String name;
  final List<int> ids;
  final SpendGroup group;
  final int existing, reference, occurrences;
  final bool confirmed;

  PlanCategory(
    this.name,
    this.ids,
    this.group,
    this.existing,
    this.reference,
    this.occurrences,
    this.confirmed,
  );
  int get id => ids.first;
  bool get adjustable => group.tip != null;
  int get starting {
    // Keep recurring obligations and already approved caps. An unusual
    // expense that appeared only once should not override a given limit.
    if (confirmed || occurrences == 0) return existing;
    if (existing > 0 && (!adjustable || occurrences == 1)) return existing;
    return existing == 0 ? reference : math.min(existing, reference);
  }
}

/// All plan amounts, including user edits, are whole rubles to match
/// BudgetCategory.planMonthly. Convert history from kopecks only once.
class BudgetPlan {
  final List<PlanCategory> categories;
  final int trips, samples;
  final bool travelOffline;
  final List<SpendMonth> history;
  final DateTime month;

  BudgetPlan._(this.categories, this.trips, this.samples, this.travelOffline, this.history, this.month);

  factory BudgetPlan.create({
    required List<BudgetCategory> catalog,
    required List<SpendMonth> history,
    required DateTime month,
    required int trips,
    required MonthlyLimits limits,
    bool travelOffline = false,
  }) {
    final byName = <String, List<BudgetCategory>>{};
    for (final c in catalog) {
      if (c.id <= 0 || isTravelBudgetCategory(c)) continue;
      (byName[categoryKey(c.name)] ??= []).add(c);
    }
    final previous = limits.project(catalog);
    final buckets = <Map<String, int>>[];
    for (final m in history) {
      final monthSum = <String, int>{};
      for (final r in m.records.where((r) => !r.trip)) {
        final key = categoryKey(r.label);
        if (!byName.containsKey(key)) continue;
        monthSum[key] = (monthSum[key] ?? 0) + r.cents;
      }
      if (monthSum.isNotEmpty) buckets.add(monthSum);
    }
    final rows = <PlanCategory>[];
    for (final entry in byName.entries) {
      final members = entry.value..sort((a, b) => b.planMonthly.compareTo(a.planMonthly));
      final ids = members.map((c) => c.id).toList();
      final existing = previous.categories
          .where((c) => ids.contains(c.id))
          .fold<int>(0, (n, c) => n + c.planMonthly);
      final values = [for (final b in buckets) b[entry.key] ?? 0]..sort();
      final seen = values.where((v) => v > 0).length;
      // A median resists large one-off purchases and a short current month.
      // For sporadic costs use an average over all recorded months.
      final cents = values.isEmpty
          ? 0
          : values.length == 3 && seen >= 2
          ? values[1]
          : (values.fold<int>(0, (n, v) => n + v) / values.length).round();
      final rounded = cents < 10000 ? (cents / 100).ceil() : (cents / 10000).round() * 100;
      rows.add(
        PlanCategory(
          members.first.name,
          ids,
          SpendGroup.of(entry.key),
          existing,
          rounded,
          seen,
          ids.any(previous.owners.containsKey),
        ),
      );
    }
    rows.sort((a, b) => math.max(b.reference, b.existing).compareTo(math.max(a.reference, a.existing)));
    return BudgetPlan._(rows, trips, buckets.length, travelOffline, history, month);
  }

  int get existingTotal => trips + categories.fold(0, (n, c) => n + c.existing);
  int get held => history.fold(0, (n, m) => n + m.held);

  /// Reserve non-adjustable and manually edited amounts first. Express the
  /// online model's preferences as bounded weights on discretionary groups.
  PlanDraft propose({
    required int income,
    required int savings,
    Map<int, int> edited = const {},
    Map<SpendGroup, int> factors = const {},
  }) {
    final fixed = <int, int>{};
    final flexible = <int, int>{};
    for (final row in categories) {
      if (edited.containsKey(row.id) || !row.adjustable || row.confirmed) {
        fixed[row.id] = edited[row.id] ?? row.starting;
      } else {
        final factor = (factors[row.group] ?? 100).clamp(0, 130);
        flexible[row.id] = ((row.starting * factor + 50) ~/ 100).clamp(0, MonthLimit.maximum);
      }
    }
    final left = math.max(0, income - savings - trips - fixed.values.fold<int>(0, (a, b) => a + b));
    final requested = flexible.values.fold<int>(0, (a, b) => a + b);
    final caps = {...fixed};
    // Round down when compressed, so rounding cannot create a deficit.
    for (final entry in flexible.entries) {
      caps[entry.key] = requested <= left ? entry.value : entry.value * left ~/ requested;
    }
    return PlanDraft(this, income, savings, caps, Map.of(edited), Map.of(factors));
  }
}

class PlanDraft {
  final BudgetPlan plan;
  final int income, savings;
  final Map<int, int> caps, edited;
  final Map<SpendGroup, int> factors;
  PlanDraft(this.plan, this.income, this.savings, this.caps, this.edited, this.factors);
  int get total => plan.trips + caps.values.fold<int>(0, (n, v) => n + v);
  int get remaining => income - savings - total;
  int committed(Set<int> selected) =>
      plan.trips +
      plan.categories.fold<int>(0, (n, c) => n + (selected.contains(c.id) ? caps[c.id]! : c.existing));
  List<MonthLimit> changes(Set<int> selected) => [
    for (final row in plan.categories)
      if (selected.contains(row.id)) MonthLimit(row.ids, caps[row.id]!),
  ];
  Iterable<PlanCategory> get movable => plan.categories.where(
    (r) => r.adjustable && !r.confirmed && !edited.containsKey(r.id) && r.starting > 0,
  );
  PlanDraft adjust(Map<SpendGroup, int> next) =>
      plan.propose(income: income, savings: savings, edited: edited, factors: next);

  /// Fixed, coarse labels and rounded percentages only. No amounts, IDs,
  /// dates, custom category names or individual transactions.
  String get preview {
    final groups = <SpendGroup, int>{};
    for (final row in movable) {
      groups[row.group] = (groups[row.group] ?? 0) + row.starting;
    }
    String pct(int n) => '${(n * 100 / income).round()}%';
    final base = total - movable.fold<int>(0, (n, row) => n + caps[row.id]!);
    return [
      'Цель накоплений — ${pct(savings)} дохода. Уже учтено на поездки, защищённые и заданные вручную лимиты — ${pct(base)} дохода.',
      'Месяцев с расходами — ${plan.samples}.',
      if (plan.travelOffline || plan.history.any((m) => m.missing || m.offline))
        'История может быть неполной.',
      if (groups.isEmpty)
        'Нет категорий для автоматического изменения.'
      else
        'Ориентиры по изменяемым группам в долях дохода — ${groups.entries.map((e) => '${e.key.title} (${e.key.name}) ${pct(e.value)}').join(', ')}.',
      'После накоплений и ВСЕХ лимитов, включая гибкие группы, ${remaining < 0 ? 'не хватает' : 'остаётся свободно'} ${pct(remaining.abs())} дохода.',
    ].join(' ');
  }
}
