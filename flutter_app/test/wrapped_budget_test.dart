import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/data/wrapped_budget.dart';
import 'package:movie_app/models/budget.dart';

void main() {
  final raw = <String, dynamic>{
    'year': 2026,
    'has_data': true,
    'money': {
      'own_total': 12,
      'total': 12,
      'monthly': [12, ...List.filled(11, 0)],
    },
    'travel': {'count': 0, 'places': <Map<String, dynamic>>[]},
  };
  final ledger = LocalLedger(
    read: (_) => jsonEncode({
      'version': 1,
      'user': 7,
      'expenses': [
        {
          'id': -1,
          'date': '2026-01-02',
          'amount': 13,
          'amount_cents': 1275,
          'merchant': 'Cafe',
          'category_id': 2,
        },
        {'id': -2, 'date': '2025-12-31', 'amount': 88},
      ],
      'trips': [
        {
          'id': -3,
          'name': 'Тест',
          'start_date': '2026-03-19',
          'end_date': '2026-03-21',
        },
      ],
      'travel': [
        {
          'id': -4,
          'trip_id': -3,
          'date': '2026-02-15',
          'amount': 4,
          'amount_cents': 350,
        },
      ],
      'review': [
        {
          'page': 1,
          'label': 'Test',
          'group': 'Test',
          'cents': 55000,
          'date': '2026-01-01',
        },
      ],
    }),
  )..open(7);
  test(
    'annual totals count imported rows once and round after summing cents',
    () async {
      final data = {...raw};
      await addRegularBreakdown(
        data,
        (m) async => [
          {
            'date': '2026-01-01',
            'amount': 12,
            'cat_name': 'Еда',
            'merchant': 'CAFE',
          },
        ],
      );
      final copy = jsonEncode(data);
      for (int i = 0; i < 2; i++) {
        final w = includeStatement(data, ledger, [
          const BudgetCategory(id: 2, name: 'Еда'),
        ]);
        expect(w.money.total, 28);
        expect(w.money.monthly.first, 25);
        expect(w.money.topMerchantCount, 2);
        expect(w.money.byCategory.first.amount, 25);
        expect(w.travel.places.single.name, 'Тест');
        expect(w.travel.days, 3);
        expect(jsonEncode(data), copy);
      }
    },
  );

  test('incomplete category detail never creates a false ranking', () async {
    final data = {...raw};
    await addRegularBreakdown(data, (m) async => []);
    final w = includeStatement(data, ledger, []);
    expect(w.money.total, 28);
    expect(w.money.byCategory, isEmpty);
    expect(w.money.topMerchant, isNull);
  });
}
