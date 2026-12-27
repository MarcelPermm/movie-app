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
  Map<String,dynamic>? _base;
  Map<String,dynamic>? get base => _base;
  int generation=0;
  List<Expense> _regular = const [];
  List<Trip> _trips = const [];
  List<TripExpense> _travel = const [];
  bool readError = false;
  List<ReviewRow> _review = const [];
  List<ReviewRow> get review => _review;

  List<Expense> get regular => _regular;
  List<Trip> get trips => _trips;
  List<TripExpense> get travel => _travel;

  void open(int? user) {
    generation++;
    _base=null;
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
      _review = List.unmodifiable(
        (data['review'] as List? ?? const []).cast<Map<String, dynamic>>().map(ReviewRow.fromJson),
      );
      _base=data['cloudBase'] as Map<String,dynamic>?;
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

  Map<String,dynamic> snapshot(Map<String,dynamic> plans) => jsonDecode(jsonEncode({
    'version':1,'user':_user,'expenses':regular,'travel':travel,'trips':trips,
    'review':review,'plans':plans,
  })) as Map<String,dynamic>;

  static Map<String,dynamic> normalize(int user,Map<String,dynamic> doc){
    final parsed=LocalLedger(read:(_)=>jsonEncode(doc))..open(user);
    if(parsed.readError)throw const FormatException('Invalid account ledger');
    return parsed.snapshot(doc['plans'] as Map<String,dynamic>);
  }

  void install(int user,Map<String,dynamic> doc){
    if(readError||_user!=user)throw StateError('Account changed');
    final normalized=normalize(user,doc);
    _write(user,jsonEncode({...normalized,'cloudBase':normalized}));
    _base=normalized;
    _set((normalized['expenses'] as List).cast<Map<String,dynamic>>().map(Expense.fromJson).toList(),
      (normalized['trips'] as List).cast<Map<String,dynamic>>().map(Trip.fromJson).toList(),
      (normalized['travel'] as List).cast<Map<String,dynamic>>().map(TripExpense.fromJson).toList());
    _review=List.unmodifiable((normalized['review'] as List).cast<Map<String,dynamic>>().map(ReviewRow.fromJson));
    generation++;
    notifyListeners();
  }

  void _save({List<Expense>? regular, List<Trip>? trips, List<TripExpense>? travel}) {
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
        'review': _review,
        if(_base!=null)'cloudBase':_base,
      }),
    );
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
    final ids = {...regular.map((x) => x.id), ...trips.map((x) => x.id), ...travel.map((x) => x.id)};
    // Multiple devices may add expenses offline at the same time.
    final rng=Random.secure();
    int id;
    do {id= -100000000-rng.nextInt(900000000);} while(ids.contains(id));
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

/// Неразобранные операции никогда не участвуют в подсчёте расходов.
class ReviewRow {
  final String date;
  final String label;
  final String group;
  final int cents;
  final int page;
  ReviewRow.fromJson(Map<String, dynamic> row)
    : date = row['date'] as String,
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
  };
}
