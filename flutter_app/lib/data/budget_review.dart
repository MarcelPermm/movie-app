import '../core/local_ledger.dart';
import '../core/local_store.dart';
import '../models/budget.dart';
import '../models/trip.dart';
import 'budget_repository.dart';

/// An isolated snapshot for the date on the bank row. Opening a statement
/// must not navigate the main budget or write into its local-first cache.
class ReviewMonth {
  final int total;
  final bool incomplete;
  final List<BudgetEntry> matches;
  ReviewMonth._(this.total, this.incomplete, this.matches);

  static Future<ReviewMonth> load(BudgetRepository repo, ReviewRow row) async {
    final owner = repo.session.userId;
    final date = DateTime.tryParse(row.date);
    if (date == null || owner == null) return ReviewMonth._(0, true, []);
    final key = '${date.year}-${date.month}';
    final prefix = row.date.substring(0, 7);
    final opened = repo.month.year == date.year && repo.month.month == date.month;
    final cached = LocalStore.readList(repo.cacheKey('budget::expenses::$key'));
    final cachedTrips = LocalStore.readList(repo.cacheKey('budget::trips::$key'));
    var payments = opened
        ? repo.expenses.where((e) => !LocalLedger.owns(e.id)).toList()
        : (cached ?? []).map(Expense.fromJson).toList();
    var trips = opened
        ? repo.tripSpending.where((t) => !LocalLedger.owns(t.tripId)).toList()
        : (cachedTrips ?? []).map(TripSpending.fromJson).toList();
    var incomplete = !opened || repo.lastError != null || cached == null || cachedTrips == null;
    if (incomplete && repo.pendingWrites == 0) {
      try {
        final period = {'year': '${date.year}', 'month': '${date.month}'};
        final result = await Future.wait([
          repo.api.get('/budget/expenses', query: period),
          repo.api.get('/budget/events', query: {...period, 'with_payments': 'true'}),
        ]);
        if (owner != repo.session.userId || repo.pendingWrites > 0) {
          throw StateError('Данные изменились');
        }
        if (result[0] is List) {
          payments = (result.first as List).cast<Map<String, dynamic>>().map(Expense.fromJson).toList();
          if (result[1] is Map && result[1]['expenses'] is List) {
            trips = [
              for (final e in (result[1]['expenses'] as List).cast<Map<String, dynamic>>().map(
                TripExpense.fromJson,
              ))
                if (e.isPaid) TripSpending(tripId: e.tripId, tripName: 'Поездка', tripEmoji: '', expense: e),
            ];
            incomplete = false;
          }
        }
      } on Object {
        incomplete = true;
      }
    }
    if (owner != repo.session.userId) throw StateError('Сменился аккаунт');
    final ledger = repo.session.ledger;
    final entries = [
      for (final e in [...payments, ...ledger.regular])
        if (e.date.startsWith(prefix)) BudgetEntry.own(e),
      for (final t in trips)
        if (t.expense.isPaid && t.expense.date.startsWith(prefix)) BudgetEntry.trip(t),
      for (final e in ledger.travel)
        if (e.isPaid && e.date.startsWith(prefix))
          BudgetEntry.trip(TripSpending(tripId: e.tripId, tripName: 'Поездка', tripEmoji: '', expense: e)),
    ];
    final total = entries.fold<int>(0, (n, e) => n + e.cents);
    final ranked = <(BudgetEntry, int)>[];
    for (final e in entries) {
      final day = DateTime.tryParse(e.date);
      if (day == null || e.own?.id == row.decision?['expense_id'] && e.own != null) continue;
      final distance = day.difference(date).inDays.abs();
      final diff = (e.cents - row.cents).abs();
      // Include rounded entries, but do not claim a match automatically.
      if (distance > 2 || diff > row.cents * .15 && diff > 1000) continue;
      ranked.add((e, diff + distance * 100));
    }
    ranked.sort((a, b) => a.$2.compareTo(b.$2));
    return ReviewMonth._(total, incomplete, [for (final p in ranked) p.$1]);
  }
}
