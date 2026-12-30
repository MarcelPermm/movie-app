import '../core/api_client.dart';
import '../core/local_ledger.dart';
import '../core/local_store.dart';
import '../core/life_store.dart';
import '../core/trip_aliases.dart';
import '../models/json.dart';
import '../models/trip.dart';
import 'budget_math.dart';
import 'local_first_repository.dart';

/// Поездки и события с собственным бюджетом.
///
/// Список поездок кэшируется целиком, расходы — отдельно по каждой поездке.
/// Так открытие поездки не тянет за собой чужие траты, а список остаётся
/// лёгким: в нём достаточно итоговых сумм, которые считает сервер.
class TripRepository extends LocalFirstRepository {
  TripRepository({required super.api, required super.session}) {
    session.ledger.addListener(notifyListeners);
    session.tripIdsChanged.addListener(_adoptIds);
  }

  void _adoptIds() {
    _trips = readCache(_tripsKey).map(Trip.fromJson).toList();
    for (final old in _expenses.keys.toList()) {
      final id = TripAliases.trip(session.userId, old);
      if (id != old) _expenses.remove(old);
      _expenses[id] = readCache(
        _expensesKey(id),
      ).map(TripExpense.fromJson).toList();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    session.ledger.removeListener(notifyListeners);
    session.tripIdsChanged.removeListener(_adoptIds);
    super.dispose();
  }

  List<Trip> _trips = [];
  List<Trip> get trips =>
      List.unmodifiable([...session.ledger.trips, ..._trips]);

  /// Поездки верхнего уровня: то, что лежит внутри групп, показывается
  /// уже внутри самой группы.
  List<Trip> get rootTrips => trips.where((t) => t.parentId == null).toList();

  List<Trip> childrenOf(int groupId) =>
      _trips.where((t) => t.parentId == groupId).toList();

  /// Ближайшие предстоящие — их выносим наверх списка.
  List<Trip> get upcoming {
    final list = rootTrips.where((t) => t.daysUntil != null).toList()
      ..sort((a, b) => (a.daysUntil ?? 0).compareTo(b.daysUntil ?? 0));
    return list;
  }

  final Map<int, List<TripExpense>> _expenses = {};
  final _creating = <String>{};

  // Direct POSTs can complete after the user has edited the temporary
  // record. Re-key the current cache just like a replayed POST, never
  // replace newer edits with the original request echoed by the server.
  Future<void> _acceptCreated(
    int owner,
    String path,
    String ref,
    dynamic result,
  ) async {
    if (owner != session.userId || result is! Map || result['id'] is! int) {
      return;
    }
    if (!await TripAliases.record(
      owner,
      TripAliases.resolve(owner, path),
      ref,
      result['id'],
    )) {
      return;
    }
    if (owner != session.userId) return;
    session.tripIdsChanged.value++;
    session.tripPaymentsChanged.value++;
  }

  // Never report zero for a server trip whose payments have never arrived.
  final _knownDetails = <int>{};
  bool hasExpenseDetails(int id) =>
      LocalLedger.owns(id) ||
      id < 0 ||
      _knownDetails.contains(id) ||
      (_expenses[id]?.isNotEmpty ?? false);

  List<TripExpense> expensesOf(int tripId) => LocalLedger.owns(tripId)
      ? session.ledger.travel.where((e) => e.tripId == tripId).toList()
      : List.unmodifiable(_expenses[tripId] ?? const []);

  Trip? tripById(int id) {
    id = TripAliases.trip(session.userId, id);
    for (final t in trips) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Города многогородней поездки — по датам.
  List<Trip> citiesOf(int groupId) {
    final list = childrenOf(groupId);
    list.sort((a, b) => (a.startDate ?? '').compareTo(b.startDate ?? ''));
    return list;
  }

  /// Сколько потрачено всего. У группы сами траты лежат в городах,
  /// поэтому её собственный итог почти всегда ноль — складываем детей.
  int actualOf(Trip trip) => trip.isGroup
      ? groupActualOf(trip, childrenOf(trip.id))
      : trip.actualTotal;

  int actualCentsOf(Trip trip) => LocalLedger.owns(trip.id)
      ? expensesOf(trip.id).fold<int>(0, (sum, e) => sum + e.cents)
      : actualOf(trip) * 100;

  /// План поездки. У группы — сумма планов городов, как на сайте:
  /// план самой группы фиксируется в момент объединения и потом устаревает.
  int plannedOf(Trip trip) =>
      trip.isGroup ? groupPlanOf(trip, childrenOf(trip.id)) : trip.plannedTotal;

  /// Все траты поездки вместе с тратами её городов.
  List<TripExpense> expensesOfTree(Trip trip) => [
    ...expensesOf(trip.id),
    if (trip.isGroup)
      for (final c in childrenOf(trip.id)) ...expensesOf(c.id),
  ];

  /// Траты поездки и всех её городов за один заход в сеть.
  ///
  /// Отдельные loadExpenses тут не годятся: runSync не пускает второе
  /// обновление, пока идёт первое, и города загрузились бы через один.
  Future<void> loadTree(int tripId, {bool forceRefresh = false}) async {
    if (LocalLedger.owns(tripId)) return;
    tripId = TripAliases.trip(session.userId, tripId);
    final trip = tripById(tripId);
    final ids = [
      tripId,
      if (trip != null && trip.isGroup) ...childrenOf(tripId).map((c) => c.id),
    ];

    for (final id in ids) {
      final cached = LocalStore.readList(_expensesKey(id));
      if (cached != null) {
        _knownDetails.add(id);
      } else {
        _knownDetails.remove(id);
      }
      _expenses[id] = (cached ?? const []).map(TripExpense.fromJson).toList();
    }
    notifyListeners();

    final stale = ids.any((id) => isStale(_expensesKey(id)));
    if (!forceRefresh && !stale) return;

    final owner = session.userId;
    await runSync(() async {
      if (_creating.isNotEmpty || pendingWrites > 0 || owner != session.userId) {
        return;
      }
      for (var i = 0; i < ids.length; i++) {
        ids[i] = TripAliases.trip(owner, ids[i]);
      }
      final results = await Future.wait(
        ids.map((id) => api.get('/trips/$id/expenses')),
      );
      for (var i = 0; i < ids.length; i++) {
        if (owner != session.userId ||
            pendingWrites > 0 ||
            _creating.isNotEmpty) {
          return;
        }
        await _installExpenses(ids[i], results[i]);
      }
    });
  }

  // ─── Несколько городов в одной поездке ─────────────────────────────
  //
  // На сервере многогородняя поездка — это группа, а города — обычные
  // поездки внутри неё. Объединение требует настоящих id с сервера, поэтому
  // эти операции работают только при наличии сети и не ложатся в очередь.

  /// Добавить город. Если [parent] — обычная поездка, она превращается в
  /// первый город новой группы с тем же названием.
  ///
  /// Возвращает id группы, в которой теперь лежит город, или null при ошибке
  /// (текст ошибки — в [lastError]).
  Future<int?> addCity(
    Trip parent, {
    required String name,
    String emoji = '📍',
    String? startDate,
    String? endDate,
    int plannedTotal = 0,
  }) async {
    if (LocalLedger.owns(parent.id)) return null;
    try {
      final created = await api.post(
        '/trips',
        queueOnFailure: false,
        body: {
          'name': name.trim(),
          'emoji': emoji,
          'start_date': ?startDate,
          'end_date': ?endDate,
          'planned_total': plannedTotal,
          'event_type': 'trip',
        },
      );
      if (created is! Map) throw ApiException('Сервер не вернул новый город');
      final cityId = asInt(created['id']);
      final group = await api.post(
        '/trips/group',
        queueOnFailure: false,
        body: {
          'trip_a': parent.id,
          'trip_b': cityId,
          if (!parent.isGroup) 'name': parent.name,
          if (!parent.isGroup) 'emoji': parent.emoji,
        },
      );
      await _reloadTrips();
      return group is Map ? asInt(group['id']) : null;
    } on ApiException catch (e) {
      _reportError(e.message);
      return null;
    }
  }

  /// Объединить две поездки в одну многогороднюю.
  Future<int?> groupWith(Trip a, Trip b) async {
    if (LocalLedger.owns(a.id) || LocalLedger.owns(b.id)) return null;
    try {
      final group = await api.post(
        '/trips/group',
        queueOnFailure: false,
        body: {
          'trip_a': a.id,
          'trip_b': b.id,
          if (!a.isGroup && !b.isGroup) 'name': a.name,
          if (!a.isGroup && !b.isGroup) 'emoji': a.emoji,
        },
      );
      await _reloadTrips();
      return group is Map ? asInt(group['id']) : null;
    } on ApiException catch (e) {
      _reportError(e.message);
      return null;
    }
  }

  /// Вынести город из поездки — он снова станет отдельной поездкой.
  Future<bool> ungroup(Trip city) async {
    if (LocalLedger.owns(city.id)) return false;
    try {
      await api.post('/trips/${city.id}/ungroup', queueOnFailure: false);
      await _reloadTrips();
      return true;
    } on ApiException catch (e) {
      _reportError(e.message);
      return false;
    }
  }

  /// Перечитать список поездок сразу, в обход runSync: тот молча
  /// пропускает обновление, если параллельно уже идёт другое.
  Future<void> _reloadTrips() async {
    final data = await api.get('/trips');
    await writeCache(_tripsKey, (data as List?) ?? const [], fromServer: true);
    _trips = readCache(_tripsKey).map(Trip.fromJson).toList();
    _error = null;
    notifyListeners();
  }

  String? _error;

  /// Последняя ошибка операций с городами — для подсказки на экране.
  String? get cityError => _error;

  void _reportError(String message) {
    _error = message;
    notifyListeners();
  }

  String get _tripsKey => cacheKey('trips');
  String _expensesKey(int tripId) => cacheKey('trip::$tripId::expenses');

  Future<void> load({bool forceRefresh = false}) async {
    _trips = readCache(_tripsKey).map(Trip.fromJson).toList();
    notifyListeners();
    if (forceRefresh || isStale(_tripsKey)) await refresh();
  }

  Future<void> refresh() => runSync(() async {
    final key = _tripsKey;
    if (pendingWrites > 0 || _creating.isNotEmpty) return;
    final data = await api.get('/trips');
    if (key != _tripsKey || pendingWrites > 0 || _creating.isNotEmpty) return;
    await writeCache(_tripsKey, (data as List?) ?? const [], fromServer: true);
    _trips = readCache(_tripsKey).map(Trip.fromJson).toList();
  });

  Future<void> refreshWithExpenses() async {
    final owner = session.userId;
    await refresh();
    if (lastError != null || owner != session.userId) return;
    for (final id in _expenses.keys.toList()) {
      if (owner != session.userId) return;
      if (id > 0 && tripById(id) != null) {
        await loadExpenses(id, forceRefresh: true);
        if (lastError != null) return;
      }
    }
  }

  Future<void> _saveTrips() =>
      writeCache(_tripsKey, _trips.map((t) => t.toJson()).toList());

  // ─── Поездки ────────────────────────────────────────────────────────

  Future<void> addTrip({
    required String name,
    String emoji = '✈️',
    String? startDate,
    String? endDate,
    int plannedTotal = 0,
    String eventType = 'trip',
    String subtitle = '',
  }) async {
    final title = name.trim();
    final owner = session.userId;
    if (title.isEmpty || owner == null) return;

    final temp = Trip(
      id: LocalFirstRepository.nextTempId(),
      name: title,
      emoji: emoji,
      startDate: startDate,
      endDate: endDate,
      plannedTotal: plannedTotal,
      eventType: eventType,
      subtitle: subtitle,
    );
    final ref = '${temp.id}:${LifeStore.newId()}';
    _creating.add(ref);
    try {
      _trips = [temp, ..._trips];
      notifyListeners();
      await _saveTrips();
      if (owner != session.userId) return;

      final created = await push(
        () => api.post(
          '/trips',
          body: {
            'client_ref': ref,
            'name': title,
            'emoji': emoji,
            'start_date': ?startDate,
            'end_date': ?endDate,
            'planned_total': plannedTotal,
            'event_type': eventType,
            'subtitle': subtitle,
          },
        ),
      );
      await _acceptCreated(owner, '/trips', ref, created);
    } finally {
      _creating.remove(ref);
    }
  }

  Future<void> updateTrip(
    Trip trip, {
    String? name,
    String? emoji,
    String? subtitle,
    int? plannedTotal,
    String? startDate,
    String? endDate,
  }) async {
    final owner = session.userId;
    final tripId = TripAliases.trip(owner, trip.id);
    if (LocalLedger.owns(trip.id)) {
      session.ledger.updateTrip(
        trip.copyWith(
          name: name,
          emoji: emoji,
          subtitle: subtitle,
          plannedTotal: plannedTotal,
          startDate: startDate,
          endDate: endDate,
        ),
      );
      return;
    }
    _trips = _trips
        .map(
          (t) => t.id == tripId
              ? t.copyWith(
                  name: name,
                  emoji: emoji,
                  subtitle: subtitle,
                  plannedTotal: plannedTotal,
                  startDate: startDate,
                  endDate: endDate,
                )
              : t,
        )
        .toList();
    // Город поменял даты или план — у группы они складываются из городов,
    // пересчитываем сразу, не дожидаясь сервера.
    if (trip.parentId != null) _recalcGroup(trip.parentId!);
    notifyListeners();
    await _saveTrips();
    if (owner != session.userId) return;

    await push(
      () => api.patch(
        '/trips/$tripId',
        body: {
          'name': ?name,
          'emoji': ?emoji,
          'subtitle': ?subtitle,
          'planned_total': ?plannedTotal,
          'start_date': ?startDate,
          'end_date': ?endDate,
        },
      ),
    );
  }

  /// Даты группы — от первого города до последнего, план — сумма городов.
  /// Так же считает сервер.
  void _recalcGroup(int groupId) {
    final kids = childrenOf(groupId);
    if (kids.isEmpty) return;
    final rollup = groupRollup(kids);
    _trips = _trips
        .map(
          (t) => t.id == groupId
              ? t.copyWith(
                  startDate: rollup.start,
                  endDate: rollup.end,
                  plannedTotal: rollup.plan,
                )
              : t,
        )
        .toList();
  }

  Future<void> removeTrip(Trip trip) async {
    if (LocalLedger.owns(trip.id)) {
      session.ledger.removeTrip(trip.id);
      return;
    }
    final owner = session.userId;
    final tripId = TripAliases.trip(owner, trip.id);
    final removed = {tripId, ...childrenOf(tripId).map((c) => c.id)};
    final original = _trips.where((t) => removed.contains(t.id)).toList();
    _trips = _trips.where((t) => !removed.contains(t.id)).toList();
    notifyListeners();
    await _saveTrips();
    if (owner != session.userId) return;
    var refused = false;
    await push(
      () => api.delete('/trips/$tripId'),
      rollback: () => refused = true,
      ignoreConflict: false,
    );
    if (owner != session.userId) return;
    if (refused) {
      _trips = [
        ..._trips,
        ...original.where((t) => !_trips.any((p) => p.id == t.id)),
      ];
      notifyListeners();
      await _saveTrips();
      return;
    }
    for (final id in removed) {
      _knownDetails.remove(id);
      _expenses.remove(id);
      if (owner == session.userId) await LocalStore.remove(_expensesKey(id));
    }
    if (owner != null) await TripAliases.forgetAttachments(owner, removed);
  }

  // ─── Расходы поездки ────────────────────────────────────────────────

  /// Читает траты из кэша сразу, за свежими идёт в сеть только при нужде.
  Future<void> loadExpenses(int tripId, {bool forceRefresh = false}) async {
    if (LocalLedger.owns(tripId)) return;
    tripId = TripAliases.trip(session.userId, tripId);
    final key = _expensesKey(tripId);
    _expenses[tripId] = readCache(key).map(TripExpense.fromJson).toList();
    notifyListeners();

    if (!forceRefresh && !isStale(key)) return;

    await runSync(() async {
      if (_creating.isNotEmpty ||
          pendingWrites > 0 ||
          key != _expensesKey(tripId)) {
        return;
      }
      final data = await api.get('/trips/$tripId/expenses');
      if (_creating.isNotEmpty ||
          pendingWrites > 0 ||
          key != _expensesKey(tripId)) {
        return;
      }
      await _installExpenses(TripAliases.trip(session.userId, tripId), data);
    });
  }

  Future<void> _installExpenses(int tripId, dynamic rows) async {
    if (rows is! List) throw ApiException('Нет списка платежей');
    final unique = <int, TripExpense>{};
    for (final item in rows) {
      final e = TripExpense.fromJson(Map<String, dynamic>.from(item));
      if (e.tripId == tripId) unique[e.id] = e;
    }
    _expenses[tripId] = unique.values.toList();
    _knownDetails.add(tripId);
    await _saveExpenses(tripId, fromServer: true);
  }

  // A budget line is a projection of the trip payment, never a second
  // purchase. Rebuild only the affected months, including the *old* month
  // of a moved or removed payment. A partial view must not be marked fresh.
  Future<void> _saveExpenses(int tripId, {bool fromServer = false}) async {
    final key = _expensesKey(tripId);
    final old = readCache(key).map(TripExpense.fromJson).toList();
    final current = _expenses[tripId] ?? const <TripExpense>[];
    final trip = tripById(tripId);
    await writeCache(
      key,
      current.map((e) => e.toJson()).toList(),
      fromServer: fromServer,
    );
    if (trip == null || key != _expensesKey(tripId)) return;
    String? period(TripExpense e) {
      final date = parseDate(e.date);
      return date == null ? null : '${date.year}-${date.month}';
    }

    final months = {
      ...old.map(period),
      ...current.map(period),
    }.whereType<String>();
    for (final month in months) {
      if (key != _expensesKey(tripId)) return;
      final budgetKey = cacheKey('budget::trips::$month');
      final known = {
        for (final e in [...old, ...current]) e.id,
      };
      final rows = readCache(budgetKey).where(
        (t) =>
            t['trip_id'] != tripId ||
            (!fromServer && !known.contains(t['expense']?['id'])),
      );
      await writeCache(budgetKey, [
        ...rows,
        for (final e in current)
          if (e.isPaid && period(e) == month)
            TripSpending(
              tripId: tripId,
              tripName: trip.name,
              tripEmoji: trip.emoji,
              expense: e,
            ).toJson(),
      ]);
    }
    if (months.isNotEmpty && key == _expensesKey(tripId)) {
      session.tripPaymentsChanged.value++;
    }
  }

  /// Пересчёт итога поездки на месте.
  ///
  /// Сервер считает сумму сам, но ответа мы не ждём: карточка в списке
  /// должна обновиться сразу, как только добавили трату.
  void _recalcTotal(int tripId) {
    final total = (_expenses[tripId] ?? const []).fold<int>(
      0,
      (sum, e) => sum + e.amount,
    );
    _trips = _trips
        .map((t) => t.id == tripId ? t.copyWith(actualTotal: total) : t)
        .toList();
  }

  Future<void> addExpense(
    int tripId, {
    required int amount,
    int? amountCents,
    DateTime? date,
    int? plannedAmount,
    String category = '',
    String note = '',
    String city = '',
    String day = '',
  }) async {
    final dateStr = ymd(date ?? DateTime.now());
    if (LocalLedger.owns(tripId)) {
      session.ledger.addTravel(
        tripId,
        amount: amount,
        amountCents: amountCents,
        date: dateStr,
        plannedAmount: plannedAmount,
        category: category,
        note: note,
        city: city,
        day: day,
      );
      return;
    }

    final owner = session.userId;
    if (owner == null) return;
    tripId = TripAliases.trip(owner, tripId);
    final temp = TripExpense(
      id: LocalFirstRepository.nextTempId(),
      tripId: tripId,
      date: dateStr,
      amount: amount,
      plannedAmount: plannedAmount,
      category: category,
      note: note,
      city: city,
      day: day,
    );
    final ref = '${temp.id}:${LifeStore.newId()}';
    _creating.add(ref);
    try {
      _expenses[tripId] = [...(_expenses[tripId] ?? const []), temp];
      _recalcTotal(tripId);
      notifyListeners();
      await _saveExpenses(tripId);
      if (owner != session.userId) return;
      await _saveTrips();

      var refused = false;
      if (owner != session.userId) return;
      final created = await push(
        () => api.post(
          '/trips/$tripId/expenses',
          body: {
            'client_ref': ref,
            'date': dateStr,
            'amount': amount,
            'planned_amount': ?plannedAmount,
            'category': category,
            'note': note,
            'city': city,
            'day': day,
          },
        ),
        ignoreConflict: false,
        rollback: () => refused = true,
      );
      if (owner != session.userId) return;
      if (refused) {
        _expenses[tripId]?.removeWhere((e) => e.id == temp.id);
        await _revert(tripId);
      }
      await _acceptCreated(owner, '/trips/$tripId/expenses', ref, created);
    } finally {
      _creating.remove(ref);
    }
  }

  Future<Never> _revert(int tripId) async {
    _recalcTotal(tripId);
    notifyListeners();
    await _saveExpenses(tripId);
    await _saveTrips();
    throw StateError('Платёж не принят. Проверь данные и повтори попытку.');
  }

  Future<void> updateExpense(
    TripExpense expense, {
    int? amount,
    int? amountCents,
    int? plannedAmount,
    String? category,
    String? note,
    String? city,
    DateTime? date,
    String? day,
  }) async {
    final owner = session.userId;
    final paidOn = date == null ? null : ymd(date);
    if (LocalLedger.owns(expense.tripId)) {
      session.ledger.updateTravel(
        expense.copyWith(
          amount: amount,
          amountCents: amountCents,
          plannedAmount: plannedAmount,
          category: category,
          note: note,
          city: city,
          date: paidOn,
          day: day,
        ),
      );
      return;
    }
    _expenses[expense.tripId] = (_expenses[expense.tripId] ?? const [])
        .map(
          (e) => e.id == expense.id
              ? e.copyWith(
                  date: paidOn,
                  day: day,
                  amount: amount,
                  plannedAmount: plannedAmount,
                  category: category,
                  note: note,
                  city: city,
                )
              : e,
        )
        .toList();
    _recalcTotal(expense.tripId);
    notifyListeners();
    await _saveExpenses(expense.tripId);
    if (owner != session.userId) return;
    await _saveTrips();

    if (owner != session.userId) return;
    var refused = false;
    await push(
      () => api.patch(
        '/trip-expenses/${expense.id}',
        body: {
          'amount': ?amount,
          'date': ?paidOn,
          'day': ?day,
          'planned_amount': ?plannedAmount,
          'category': ?category,
          'note': ?note,
          'city': ?city,
        },
      ),
      ignoreConflict: false,
      rollback: () => refused = true,
    );
    if (refused && session.userId == owner) {
      _expenses[expense.tripId] = [
        for (final row in _expenses[expense.tripId]!)
          row.id == expense.id ? expense : row,
      ];
      await _revert(expense.tripId);
    }
  }

  Future<void> removeExpense(TripExpense expense) async {
    if (LocalLedger.owns(expense.tripId)) {
      session.ledger.removeTravel(expense.id);
      return;
    }
    final owner = session.userId;
    final backup = _expenses[expense.tripId] ?? const <TripExpense>[];
    _expenses[expense.tripId] = backup
        .where((e) => e.id != expense.id)
        .toList();
    _recalcTotal(expense.tripId);
    notifyListeners();
    await _saveExpenses(expense.tripId);
    if (owner != session.userId) return;
    await _saveTrips();

    if (owner != session.userId) return;
    var refused = false;
    await push(
      () => api.delete('/trip-expenses/${expense.id}'),
      rollback: () => refused = true,
    );
    if (refused && owner == session.userId) {
      _expenses[expense.tripId] = backup;
      _recalcTotal(expense.tripId);
      notifyListeners();
      await _saveExpenses(expense.tripId);
      await _saveTrips();
    }
  }
}
