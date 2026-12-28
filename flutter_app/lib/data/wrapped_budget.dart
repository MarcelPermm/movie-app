import '../core/local_ledger.dart';
import '../models/budget.dart';
import '../models/json.dart';
import '../models/wrapped.dart';

/// Compose the statement at read time only. The cached annual response remains
/// the server's original snapshot, so opening it twice cannot double the import.
Wrapped includeStatement(
  Map<String, dynamic> raw,
  LocalLedger ledger,
  List<BudgetCategory> categories,
) {
  final base = Wrapped.fromJson(raw);
  final year = base.year;
  final prefix = '$year-';
  final own = ledger.regular.where((e) => e.date.startsWith(prefix)).toList();
  final trips = ledger.trips.where(
    (t) => t.startDate?.startsWith(prefix) == true,
  );
  final paid = ledger.travel.where(
    (e) => e.isPaid && e.date.startsWith(prefix),
  );
  if (ledger.readError || (own.isEmpty && trips.isEmpty && paid.isEmpty)) {
    return base;
  }

  final monthly = List.generate(
    12,
    (i) => (base.money.monthly.elementAtOrNull(i) ?? 0) * 100,
  );
  final names = {for (final c in categories) c.id: c};
  final breakdown = raw['regular_breakdown'] as List?;
  final complete = breakdown != null || base.money.ownTotal == 0;
  final buckets = <String, int>{};
  final icons = <String, String>{};
  final visits = <String, Map<String, dynamic>>{};
  void account(
    String name,
    String emoji,
    int cents,
    String? merchant,
    int count,
  ) {
    buckets[name] = (buckets[name] ?? 0) + cents;
    icons[name] = emoji;
    if (merchant == null || merchant.trim().isEmpty) return;
    final entry = visits.putIfAbsent(
      merchant.trim().toLowerCase(),
      () => {'name': merchant.trim(), 'count': 0, 'cents': 0},
    );
    entry['count'] += count;
    entry['cents'] += cents;
  }

  for (final row in breakdown ?? const []) {
    account(
      row['name'],
      row['emoji'],
      row['cents'],
      row['merchant'],
      row['count'],
    );
  }
  int ownCents = asInt(raw['regular_cents'], base.money.ownTotal * 100);
  for (final e in own) {
    final date = parseDate(e.date);
    if (date == null) continue;
    monthly[date.month - 1] += e.cents;
    ownCents += e.cents;
    final c = names[e.categoryId];
    account(
      c?.name ?? 'Без категории',
      c?.emoji ?? '💸',
      e.cents,
      e.merchant,
      1,
    );
  }
  int rub(int cents) => (cents / 100).round();
  final tripCents =
      base.money.tripsTotal * 100 + paid.fold<int>(0, (n, e) => n + e.cents);
  if (tripCents > 0) account('Поездки', '✈️', tripCents, null, 0);
  final sorted = buckets.keys.toList()
    ..sort((a, b) => buckets[b]!.compareTo(buckets[a]!));
  final leaders = visits.values.toList()
    ..sort((a, b) => asInt(b['count']).compareTo(asInt(a['count'])));
  final top = leaders.firstOrNull;
  final peak = monthly.reduce((a, b) => a > b ? a : b);
  final i = monthly.indexOf(peak);
  const months = [
    'январь',
    'февраль',
    'март',
    'апрель',
    'май',
    'июнь',
    'июль',
    'август',
    'сентябрь',
    'октябрь',
    'ноябрь',
    'декабрь',
  ];
  final travel = Map<String, dynamic>.from(raw['travel'] ?? {});
  int days = base.travel.days;
  final places = List<Map<String, dynamic>>.from(travel['places'] ?? []);
  for (final t in trips) {
    final start = t.start, end = parseDate(t.endDate);
    if (start != null && end != null && !end.isBefore(start)) {
      days += end.difference(start).inDays + 1;
    }
    places.add({
      'name': t.name,
      'emoji': t.emoji,
      'start_date': t.startDate,
      'end_date': t.endDate,
      'spent': rub(
        paid.where((e) => e.tripId == t.id).fold<int>(0, (n, e) => n + e.cents),
      ),
    });
  }
  places.sort(
    (a, b) => asString(a['start_date']).compareTo(asString(b['start_date'])),
  );
  return Wrapped.fromJson({
    ...raw,
    'has_data': true,
    'travel': {
      'days': days,
      'places': places,
      'count': base.travel.count + trips.length,
      'spent': rub(tripCents),
    },
    'money': {
      'total': rub(ownCents + tripCents),
      'own_total': rub(ownCents),
      'trips_total': rub(tripCents),
      'monthly': monthly.map(rub).toList(),
      if (peak > 0)
        'biggest_month': {
          'month': i + 1,
          'name': months[i],
          'amount': rub(peak),
        },
      if (complete)
        'by_category': [
          for (final name in sorted.take(6))
            {'name': name, 'emoji': icons[name], 'amount': rub(buckets[name]!)},
        ],
      if (complete && top != null)
        'top_merchant': {...top, 'amount': rub(top['cents'])},
    },
  });
}

/// The legacy response contains only the top six categories. Rebuild rankings
/// from regular payments only when all non-empty months match that snapshot.
Future<void> addRegularBreakdown(
  Map<String, dynamic> raw,
  Future<List<Map<String, dynamic>>?> Function(int month) load,
) async {
  final base = Wrapped.fromJson(raw);
  if (base.money.monthly.length != 12 ||
      base.money.monthly.fold<int>(0, (a, b) => a + b) != base.money.ownTotal) {
    return;
  }
  final ids = [
    for (int i = 0; i < 12; i++)
      if (base.money.monthly[i] > 0) i + 1,
  ];
  final sums = <String, Map<String, dynamic>>{};
  int cents = 0;
  for (int i = 0; i < ids.length; i += 4) {
    final batch = ids.skip(i).take(4).toList();
    final results = await Future.wait(batch.map(load));
    for (final (index, month) in batch.indexed) {
      final rows = results[index];
      if (rows == null ||
          rows.fold<int>(0, (v, r) => v + asInt(r['amount'])) !=
              base.money.monthly[month - 1]) {
        return;
      }
      for (final row in rows) {
        final e = Expense.fromJson(row);
        final category = asStringOrNull(row['cat_name']) ?? 'Без категории';
        final merchant = e.merchant?.trim() ?? '';
        final entry = sums.putIfAbsent(
          '$category\u0000$merchant',
          () => {
            'name': category,
            'emoji': asStringOrNull(row['cat_emoji']) ?? '💸',
            'merchant': merchant,
            'cents': 0,
            'count': 0,
          },
        );
        entry['cents'] += e.cents;
        entry['count'] += 1;
        cents += e.cents;
      }
    }
  }
  raw['regular_breakdown'] = sums.values.toList();
  raw['regular_cents'] = cents;
}
