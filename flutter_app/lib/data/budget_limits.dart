import '../core/local_store.dart';
import '../models/budget.dart';
import '../models/json.dart';
import 'budget_math.dart';

String categoryKey(String name) => name
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'\s*/\s*'), '/')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// A confirmed monthly limit can cover multiple IDs of the same category.
/// Never write these amounts to the server's recurring category template.
class MonthLimit {
  final List<int> ids;
  final int rubles;
  MonthLimit(Iterable<int> ids, this.rubles) : ids = List.unmodifiable(ids);
  static const maximum = 999999999;
}

class MonthlyLimits {
  final List<MonthLimit> entries;
  const MonthlyLimits([this.entries = const []]);

  static String _key(int user, DateTime month) => 'budgetPlans::${ymd(month).substring(0, 7)}::u$user';

  static MonthlyLimits read(int? user, DateTime month) {
    if (user == null) return const MonthlyLimits();
    final data = LocalStore.readMap(_key(user, month));
    final entries = <MonthLimit>[];
    final seen = <int>{};
    for (final item in data?.entries ?? const <MapEntry<String, dynamic>>[]) {
      final ids = item.key.split(',').map(int.tryParse).toList();
      final value = item.value;
      if (value is! int ||
          value < 0 ||
          value > MonthLimit.maximum ||
          ids.any((id) => id == null || id <= 0 || seen.contains(id)) ||
          ids.toSet().length != ids.length) {
        continue;
      }
      entries.add(MonthLimit(ids.cast<int>(), value));
      seen.addAll(ids.cast<int>());
    }
    return MonthlyLimits(entries);
  }

  Future<void> write(int user, DateTime month) => LocalStore.writeMap(_key(user, month), {
    for (final limit in entries) limit.ids.join(','): limit.rubles,
  }, requireSuccess: true);

  MonthlyLimits replace(List<MonthLimit> confirmed, List<BudgetCategory> categories) {
    final names = {
      for (final c in categories)
        if (!isTravelBudgetCategory(c)) c.id: categoryKey(c.name),
    };
    final edited = <int>{};
    for (final l in confirmed) {
      if (l.ids.isEmpty ||
          l.rubles < 0 ||
          l.rubles > MonthLimit.maximum ||
          l.ids.any(
            (id) => id <= 0 || names[id] == null || names[id] != names[l.ids.first] || !edited.add(id),
          )) {
        throw StateError('Invalid limit');
      }
    }
    return MonthlyLimits([
      for (final l in entries)
        if (!l.ids.any(edited.contains)) l,
      ...confirmed,
    ]);
  }

  /// Return effective limits without changing the IDs on any receipts.
  ({List<BudgetCategory> categories, Map<int, int> owners}) project(List<BudgetCategory> source) {
    final owners = <int, int>{};
    final caps = <int, int>{};
    final valid = source.where((c) => !isTravelBudgetCategory(c)).map((c) => c.id).toSet();
    for (final l in entries) {
      final ids = l.ids.where(valid.contains);
      if (ids.isEmpty) continue;
      caps[ids.first] = l.rubles;
      for (final id in ids) {
        owners[id] = ids.first;
      }
    }
    return (
      categories: [
        for (final c in source)
          if (!owners.containsKey(c.id) || owners[c.id] == c.id)
            caps.containsKey(c.id) ? c.copyWith(planMonthly: caps[c.id]) : c,
      ],
      owners: owners,
    );
  }
}
