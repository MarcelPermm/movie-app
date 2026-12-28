import 'dart:convert';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';
import '../models/budget.dart';
import '../models/trip.dart';
import 'ledger_file_io.dart' if (dart.library.js_interop) 'ledger_file_web.dart';

/// Кэш выписки и поездок синхронизируется отдельно. Диапазон коротких отрицательных
/// id не пересекается с положительными id сервера и временными метками очереди.
class LocalLedger extends ChangeNotifier {
  static bool owns(int id) => id < 0 && id > -1000000000;
  final String? Function(int) _read;
  final void Function(int, String) _write;
  LocalLedger({String? Function(int) read = readLedger, void Function(int, String) write = writeLedger})
    : _read = read,
      _write = write;

  int? _user;
  Map<String, dynamic>? _base;
  Map<String, dynamic>? get base => _base;
  int generation = 0;
  List<Expense> _regular = const [];
  List<Trip> _trips = const [];
  List<TripExpense> _travel = const [];
  bool readError = false;
  List<ReviewRow> _review = const [];
  List<ReviewRow> get review => _review;
  int get pendingReviewCount => _review.where((r) => !r.resolved).length;

  List<Expense> get regular => _regular;
  List<Trip> get trips => _trips;
  List<TripExpense> get travel => _travel;

  void open(int? user) {
    generation++;
    _base = null;
    _user = user;
    _regular = const [];
    _trips = const [];
    _travel = const [];
    _review = const [];
    readError = false;
    if (user == null) return;
    try {
      final raw = _read(user);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['user'] != user || data['version'] != 1) throw const FormatException();
      final regular = (data['expenses'] as List).cast<Map<String, dynamic>>().map(Expense.fromJson).toList();
      final trips = (data['trips'] as List).cast<Map<String, dynamic>>().map(Trip.fromJson).toList();
      final travel = (data['travel'] as List).cast<Map<String, dynamic>>().map(TripExpense.fromJson).toList();
      final ids = [...regular.map((x) => x.id), ...trips.map((x) => x.id), ...travel.map((x) => x.id)];
      if (!ids.every(owns) ||
          ids.toSet().length != ids.length ||
          travel.any((e) => !trips.any((t) => t.id == e.tripId))) {
        throw const FormatException();
      }
      _review = ReviewRow.readAll(data['review'] as List? ?? const []);
      _base = data['cloudBase'] as Map<String, dynamic>?;
      _set(regular, trips, travel);
    } on Object {
      readError = true;
    }
  }

  void _set(List<Expense> regular, List<Trip> trips, List<TripExpense> travel) {
    _regular = List.unmodifiable(regular);
    _travel = List.unmodifiable(travel);
    _trips = List.unmodifiable(
      trips.map(
        (t) => t.copyWith(
          actualTotal: (travel.where((e) => e.tripId == t.id).fold<int>(0, (sum, e) => sum + e.cents) / 100)
              .round(),
        ),
      ),
    );
  }

  Map<String, dynamic> snapshot(Map<String, dynamic> plans) =>
      jsonDecode(
            jsonEncode({
              'version': 1,
              'user': _user,
              'expenses': regular,
              'travel': travel,
              'trips': trips,
              'review': review,
              'plans': plans,
            }),
          )
          as Map<String, dynamic>;

  static Map<String, dynamic> normalize(int user, Map<String, dynamic> doc) {
    final parsed = LocalLedger(read: (_) => jsonEncode(doc))..open(user);
    if (parsed.readError) throw const FormatException('Invalid account ledger');
    return parsed.snapshot(doc['plans'] as Map<String, dynamic>);
  }

  void install(int user, Map<String, dynamic> doc) {
    if (readError || _user != user) throw StateError('Account changed');
    final normalized = normalize(user, doc);
    _write(user, jsonEncode({...normalized, 'cloudBase': normalized}));
    _base = normalized;
    _set(
      (normalized['expenses'] as List).cast<Map<String, dynamic>>().map(Expense.fromJson).toList(),
      (normalized['trips'] as List).cast<Map<String, dynamic>>().map(Trip.fromJson).toList(),
      (normalized['travel'] as List).cast<Map<String, dynamic>>().map(TripExpense.fromJson).toList(),
    );
    _review = ReviewRow.readAll(normalized['review'] as List);
    generation++;
    notifyListeners();
  }

  void _save({
    List<Expense>? regular,
    List<Trip>? trips,
    List<TripExpense>? travel,
    List<ReviewRow>? review,
  }) {
    if (readError || _user == null) throw StateError('Локальные данные недоступны');
    final nextRegular = regular ?? _regular;
    final nextTrips = trips ?? _trips;
    final nextTravel = travel ?? _travel;
    _write(
      _user!,
      jsonEncode({
        'version': 1,
        'user': _user,
        'expenses': nextRegular,
        'trips': nextTrips,
        'travel': nextTravel,
        'review': review ?? _review,
        if (_base != null) 'cloudBase': _base,
      }),
    );
    if (review != null) _review = List.unmodifiable(review);
    _set(nextRegular, nextTrips, nextTravel);
    generation++;
    notifyListeners();
  }

  void updateExpense(Expense value) =>
      _save(regular: [for (final e in _regular) e.id == value.id ? value : e]);
  void removeExpense(int id) => _save(regular: _regular.where((e) => e.id != id).toList());
  void clearMonth(String month) {
    if (_regular.any((e) => e.date.startsWith(month))) {
      _save(regular: _regular.where((e) => !e.date.startsWith(month)).toList());
    }
  }

  void updateTrip(Trip value) => _save(trips: [for (final t in _trips) t.id == value.id ? value : t]);
  void removeTrip(int id) => _save(
    trips: _trips.where((t) => t.id != id).toList(),
    travel: _travel.where((e) => e.tripId != id).toList(),
  );
  void updateTravel(TripExpense value) =>
      _save(travel: [for (final e in _travel) e.id == value.id ? value : e]);
  void removeTravel(int id) => _save(travel: _travel.where((e) => e.id != id).toList());

  /// Re-reading the same statement preserves decisions, including repeated
  /// equal-amount payments. Never post transactions as a side effect of import.
  void appendReview(int user, List<Map<String, dynamic>> rows) {
    if (_user != user) throw StateError('Сменился аккаунт');
    final seen = _review.map((e) => e.identity).toSet();
    final more = ReviewRow.readAll(rows).where((e) => seen.add(e.identity)).toList();
    if (more.isNotEmpty) _save(review: [..._review, ...more]);
  }

  /// The review decision and the expense share one atomic ledger write.
  /// Stale dialogs may not decide a second time after another device syncs.
  void decideReview(
    int user,
    ReviewRow row,
    ReviewAction action, {
    String reason = '',
    int? categoryId,
    int? matchedId,
    bool matchedTrip = false,
  }) {
    final index = _review.indexOf(row);
    if (_user != user || index < 0) throw StateError('Запись изменилась. Откройте её снова.');
    if (action == ReviewAction.pending ? row.action == action : row.resolved) {
      throw StateError('Решение уже сохранено.');
    }
    if (row.action == ReviewAction.deferred && action == ReviewAction.deferred) return;
    final expenses = [..._regular];
    int? newId;
    if (action == ReviewAction.added) {
      final date = DateTime.tryParse(row.date);
      if (row.cents <= 0 || date == null || date.toIso8601String().split('T').first != row.date) {
        throw StateError('Проверьте дату и сумму операции.');
      }
      newId = _unusedId();
      expenses.insert(
        0,
        Expense(
          id: newId,
          date: row.date,
          amount: (row.cents / 100).round(),
          amountCents: row.cents,
          categoryId: categoryId,
          merchant: row.label,
        ),
      );
    } else if (action == ReviewAction.pending && row.action == ReviewAction.added) {
      final id = row.decision?['expense_id'];
      final expense = expenses.where((e) => e.id == id).firstOrNull;
      if (id is! int ||
          !owns(id) ||
          _travel.any((e) => e.id == id) ||
          (expense != null &&
              (expense.date != row.date ||
                  expense.cents != row.cents ||
                  expense.merchant != row.label ||
                  expense.categoryId != row.decision?['category_id'] ||
                  (expense.note ?? '').isNotEmpty))) {
        throw StateError('После сверки трата была изменена или перенесена. Она сохранена.');
      }
      if (expense != null) expenses.remove(expense);
    }
    final decision = <String, dynamic>{
      'action': action.name,
      'at': DateTime.now().toUtc().toIso8601String(),
      'reason': reason.trim().isEmpty ? action.title : reason.trim(),
      'expense_id': ?newId,
      if (newId != null && categoryId != null) 'category_id': categoryId,
      if (action == ReviewAction.matched && matchedId != null) ...{
        'matched_id': matchedId,
        'matched_trip': matchedTrip,
      },
      if (row.decision != null) 'previous_action': row.action.name,
    };
    final rows = [..._review];
    rows[index] = ReviewRow.fromJson({...row.toJson(), 'review_id': row.identity, 'decision': decision});
    _save(regular: expenses, review: rows);
  }

  int _unusedId() {
    final ids = {...regular.map((x) => x.id), ...trips.map((x) => x.id), ...travel.map((x) => x.id)};
    final rng = Random.secure();
    int id;
    do {
      id = -100000000 - rng.nextInt(900000000);
    } while (ids.contains(id));
    return id;
  }

  /// Перенос между личным бюджетом и поездкой — одна запись на диск.
  void move(
    int id, {
    required int? tripId,
    required String date,
    required int amount,
    int? amountCents,
    required String category,
    required String note,
    required String merchant,
    int? categoryId,
  }) {
    if (!owns(id) || (tripId != null && !trips.any((t) => t.id == tripId))) {
      throw StateError('Для переноса нужна локальная поездка');
    }
    final original = regular.where((e) => e.id == id).firstOrNull;
    final fromTrip = travel.where((e) => e.id == id).firstOrNull;
    if (original == null && fromTrip == null) throw StateError('Расход не найден');
    final cents =
        amountCents ??
        ((original?.amount ?? fromTrip?.amount) == amount
            ? original?.amountCents ?? fromTrip?.amountCents
            : null);
    _save(
      regular: [
        for (final e in regular)
          if (e.id != id) e,
        if (tripId == null)
          Expense(
            id: id,
            date: date,
            amount: amount,
            amountCents: cents,
            categoryId: categoryId,
            merchant: merchant,
            note: note,
          ),
      ],
      travel: [
        for (final e in travel)
          if (e.id != id) e,
        if (tripId != null)
          TripExpense(
            id: id,
            tripId: tripId,
            date: date,
            amount: amount,
            amountCents: cents,
            category: category,
            note: note,
          ),
      ],
    );
  }

  void addTravel(
    int tripId, {
    required int amount,
    int? amountCents,
    required String date,
    int? plannedAmount,
    required String category,
    required String note,
    String city = '',
    String day = '',
  }) {
    if (!trips.any((t) => t.id == tripId)) throw StateError('Поездка не найдена');
    final id = _unusedId();
    _save(
      travel: [
        ..._travel,
        TripExpense(
          id: id,
          tripId: tripId,
          amount: amount,
          amountCents: amountCents,
          date: date,
          plannedAmount: plannedAmount,
          category: category,
          note: note,
          city: city,
          day: day,
        ),
      ],
    );
  }
}

enum ReviewAction {
  pending('На сверке'),
  matched('Уже учтено'),
  added('Добавлено'),
  excluded('Не моя трата'),
  deferred('Отложено');

  const ReviewAction(this.title);
  final String title;
}

/// Only the independently persisted, explicitly accepted expense counts.
class ReviewRow {
  final String date;
  final String label;
  final String group;
  final int cents;
  final int page;
  final String identity;
  final bool _explicit;
  final Map<String, dynamic>? decision;
  ReviewAction get action => ReviewAction.values.firstWhere(
    (a) => a.name == decision?['action'],
    orElse: () => ReviewAction.pending,
  );
  bool get resolved => action != ReviewAction.pending && action != ReviewAction.deferred;

  // Legacy PDFs had no bank operation id. Retain multiplicity, never dedupe
  // solely on value or page number (pagination can change between statements).
  static String _fingerprint(Map<String, dynamic> row) => jsonEncode([
    row['date'],
    row['cents'],
    (row['label'] as String).trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '),
  ]);
  static List<ReviewRow> readAll(List rows) {
    final counts = <String, int>{};
    final seen = <String>{};
    final result = <ReviewRow>[];
    for (final raw in rows) {
      final row = raw as Map<String, dynamic>;
      final key = _fingerprint(row);
      final ordinal = counts.update(key, (n) => n + 1, ifAbsent: () => 0);
      final value = ReviewRow.fromJson(row, ordinal: ordinal);
      if (!seen.add(value.identity)) throw const FormatException('Повтор номера операции');
      result.add(value);
    }
    return List.unmodifiable(result);
  }

  ReviewRow.fromJson(Map<String, dynamic> row, {int ordinal = 0})
    : identity = row['review_id'] as String? ?? '${_fingerprint(row)}#$ordinal',
      _explicit = row['review_id'] != null,
      decision = row['decision'] == null ? null : Map.unmodifiable(row['decision'] as Map),
      date = row['date'] as String,
      label = row['label'] as String,
      group = row['group'] as String,
      cents = row['cents'] as int,
      page = row['page'] as int;

  Map<String, dynamic> toJson() => {
    'date': date,
    'label': label,
    'group': group,
    'cents': cents,
    'page': page,
    if (_explicit) 'review_id': identity,
    if (decision != null) 'decision': decision,
  };
}
