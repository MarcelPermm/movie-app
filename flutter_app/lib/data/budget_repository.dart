import '../core/api_client.dart';
import '../core/life_store.dart';
import '../core/local_ledger.dart';
import '../core/trip_aliases.dart';
import '../models/budget.dart';
import '../models/json.dart';
import '../models/trip.dart';
import 'budget_math.dart';
import 'budget_limits.dart';
import 'local_first_repository.dart';

export 'budget_math.dart';

/// Бюджет: категории и траты выбранного месяца.
class BudgetRepository extends LocalFirstRepository {
  BudgetRepository({required super.api, required super.session}) {
    session.ledger.addListener(_ledgerChanged);
    session.tripPaymentsChanged.addListener(_readPayments);
  }

  void _readPayments() {
    _tripSpending = readCache(_tripKey).map(TripSpending.fromJson).toList();
    _events = readCache(_eventsKey).map(Trip.fromJson).toList();
    notifyListeners();
  }

  void _ledgerChanged() {
    _limitUser = session.userId;
    _limits = MonthlyLimits.read(_limitUser, _month);
    notifyListeners();
  }

  @override
  void dispose() {
    session.ledger.removeListener(_ledgerChanged);
    session.tripPaymentsChanged.removeListener(_readPayments);
    super.dispose();
  }

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime get month => _month;

  List<BudgetCategory> _categories = [];
  List<Expense> _expenses = [];

  List<BudgetCategory> get categories => List.unmodifiable(_categories);
  MonthlyLimits _limits = const MonthlyLimits();
  int? _limitUser;
  MonthlyLimits get activeLimits => _limitUser == session.userId ? _limits : const MonthlyLimits();
  List<BudgetCategory> get budgetCategories => activeLimits.project(_categories).categories;
  int? limitOwner(int? id) => activeLimits.project(_categories).owners[id] ?? id;
  Map<int?, int> get budgetSpentCents {
    final owners = activeLimits.project(_categories).owners;
    final totals = <int?, int>{};
    for (final e in expenses) {
      final id = owners[e.categoryId] ?? e.categoryId;
      totals[id] = (totals[id] ?? 0) + e.cents;
    }
    return totals;
  }

  Future<void> confirmLimits({
    required int user,
    required DateTime target,
    required List<MonthLimit> changes,
    bool clear = false,
  }) async {
    if (session.userId != user || (changes.isEmpty && !clear)) throw StateError('Invalid plan');
    final next = clear ? const MonthlyLimits() : MonthlyLimits.read(user, target).replace(changes, _categories);
    await next.write(user, target);
    if (session.userId != user) return;
    session.syncBudget?.call();
    if (ymd(target).substring(0, 7) == _period) {
      _limits = next;
      _limitUser = user;
    }
    notifyListeners();
  }

  String get _period => ymd(_month).substring(0, 7);
  List<Expense> get expenses {
    final period = _period;
    return List.unmodifiable([..._expenses, ...session.ledger.regular.where((e) => e.date.startsWith(period))]);
  }

  /// Траты поездок, попавшие в этот месяц (по дате самой траты).
  List<TripSpending> _tripSpending = [];
  final _creatingPayments = <String>{};
  List<TripSpending> get tripSpending {
    final local = {for (final t in session.ledger.trips) t.id: t};
    final period = _period;
    return List.unmodifiable([
      ..._tripSpending,
      for (final e in session.ledger.travel)
        if (e.isPaid && e.date.startsWith(period))
          TripSpending(
            tripId: e.tripId,
            tripName: local[e.tripId]!.name,
            tripEmoji: local[e.tripId]!.emoji,
            expense: e,
          ),
    ]);
  }

  /// Поездки, пересекающиеся с месяцем, — вместе с городами групп.
  List<Trip> _events = [];

  int get tripCents => tripSpending.fold(0, (sum, t) => sum + t.expense.cents);
  int get ownCents => expenses.fold(0, (sum, e) => sum + e.cents);
  int get totalCents => ownCents + tripCents;
  int get tripTotal => (tripCents / 100).round();

  int get ownTotal => (ownCents / 100).round();

  /// Итог месяца вместе с поездками — деньги-то одни.
  int get total => (totalCents / 100).round();

  /// Категория «Путешествия» дублирует план поездок: на одни и те же деньги
  /// получалось два плана. Главный — план самих поездок, а категорию
  /// прячем и в план месяца не считаем.
  static bool isTravelCategory(BudgetCategory c) => isTravelBudgetCategory(c);

  /// План повседневных трат — всё, кроме путешествий.
  int get regularPlan => regularPlanOf(budgetCategories);

  /// План поездок этого месяца: поездка целиком относится к месяцу,
  /// в котором началась.
  int get tripPlan => tripLines.fold(0, (sum, t) => sum + t.plan);

  int get plannedTotal => regularPlan + tripPlan;

  /// Поездки месяца с разбивкой по городам и статьям.
  ///
  /// Траты попадают в месяц по своей дате, план — целиком в месяц начала
  /// поездки. Поэтому поездка на стыке месяцев в следующем месяце видна
  /// с тратами, но без плана.
  List<TripBudgetLine> get tripLines {
    final spending = tripSpending;
    final ids = spending.map((e) => e.tripId).toSet();
    return buildTripLines(
      events: [
        ..._events,
        for (final t in session.ledger.trips)
          if (ids.contains(t.id) || (t.startDate ?? '').startsWith(_period)) t,
      ],
      spending: spending,
      month: _month,
    );
  }

  /// Сколько потрачено по каждой категории — для полосок выполнения плана.
  /// Траты поездок сюда не входят: у них свой блок и свой план.
  Map<int?, int> get spentByCategory => budgetSpentCents.map((id, cents) => MapEntry(id, (cents / 100).round()));

  /// Категории, которые есть смысл показывать: с планом или с тратами.
  /// Пустые строки с нулями только зашумляют экран. «Путешествия» видны,
  /// только если в них записали обычную трату, — и уже без плана.
  List<BudgetCategory> get visibleCategories {
    final spent = spentByCategory;
    return budgetCategories
        .where((c) => isTravelCategory(c) ? (spent[c.id] ?? 0) > 0 : c.planMonthly > 0 || (spent[c.id] ?? 0) > 0)
        .toList()
      ..sort((a, b) => b.planMonthly.compareTo(a.planMonthly));
  }

  /// Категории с планом — основной блок.
  List<BudgetCategory> get plannedCategories =>
      visibleCategories.where((c) => c.planMonthly > 0 && !isTravelCategory(c)).toList();

  /// Есть траты, но плана нет. Показываем отдельно, чтобы деньги
  /// не пропадали из виду, но и не мешались среди плановых.
  List<BudgetCategory> get unplannedCategories =>
      visibleCategories.where((c) => c.planMonthly == 0 || isTravelCategory(c)).toList();

  /// Потрачено мимо всех категорий.
  int get uncategorized => spentByCategory[null] ?? 0;

  BudgetCategory? categoryById(int? id) {
    if (id == null) return null;
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Места, где ты уже что-то покупал, — для подсказок при вводе.
  /// Их собирает сервер из истории трат.
  List<String> _merchants = [];
  List<String> get merchants => List.unmodifiable(_merchants);

  /// Подсказки, подходящие под начало ввода.
  List<String> merchantHints(String input) {
    final q = input.trim().toLowerCase();
    if (q.isEmpty) return _merchants.take(8).toList();
    return _merchants.where((m) => m.toLowerCase().contains(q)).take(8).toList();
  }

  /// Траты выбранного месяца, свежие сверху.
  List<Expense> get expensesByDate {
    final list = [...expenses];
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Сгруппированные по дню — так список читается, а не превращается
  /// в сплошную ленту одинаковых строк.
  Map<String, List<Expense>> get expensesGrouped {
    final map = <String, List<Expense>>{};
    for (final e in expensesByDate) {
      map.putIfAbsent(e.date, () => []).add(e);
    }
    return map;
  }

  /// Все траты месяца одной лентой — обычные и из поездок, по дням,
  /// свежие сверху. Иначе трата в поездке видна только в итоге, а найти
  /// и поправить её из бюджета нельзя.
  Map<String, List<BudgetEntry>> get entriesGrouped => groupBudgetEntries(expenses, tripSpending);

  String get _catKey => cacheKey('budget::categories');
  String get _expKey => cacheKey('budget::expenses::${_month.year}-${_month.month}');
  String get _merchKey => cacheKey('budget::merchants');
  String get _tripKey => cacheKey('budget::trips::${_month.year}-${_month.month}');
  String get _eventsKey => cacheKey('budget::events::${_month.year}-${_month.month}');

  Future<void> load({bool forceRefresh = false}) async {
    _limitUser = session.userId;
    _limits = MonthlyLimits.read(_limitUser, _month);
    _categories = readCache(_catKey).map(BudgetCategory.fromJson).toList();
    _expenses = readCache(_expKey).map(Expense.fromJson).toList();
    _merchants = readCache(_merchKey).map((m) => asString(m['name'])).toList();
    _tripSpending = readCache(_tripKey).map(TripSpending.fromJson).toList();
    _events = readCache(_eventsKey).map(Trip.fromJson).toList();
    notifyListeners();
    if (forceRefresh || isStale(_expKey) || isStale(_tripKey) || pendingWrites > 0) await refresh();
  }

  Future<void> refresh() => syncPeriod(() => _expKey, (key) async {
    if (pendingWrites > 0) throw ApiException('Ожидается отправка изменений');
    final results = await Future.wait([
      api.get('/budget/categories'),
      api.get('/budget/expenses', query: {'year': '${_month.year}', 'month': '${_month.month}'}),
      api.get('/budget/merchants'),
    ]);
    if (_expKey != key || pendingWrites > 0) return;
    // Мерчанты приходят простым списком строк, а кэш умеет только
    // список объектов — оборачиваем, чтобы не заводить второе хранилище.
    final rawMerchants = (results[2] as List?) ?? const [];
    await Future.wait([
      writeCache(_catKey, (results[0] as List?) ?? const [], fromServer: true),
      writeCache(key, (results[1] as List?) ?? const [], fromServer: true),
      writeCache(_merchKey, rawMerchants.map((m) => {'name': '$m'}).toList(), fromServer: true),
    ]);

    if (_expKey != key || pendingWrites > 0) return;
    _categories = readCache(_catKey).map(BudgetCategory.fromJson).toList();
    _expenses = readCache(_expKey).map(Expense.fromJson).toList();
    _merchants = readCache(_merchKey).map((m) => asString(m['name'])).toList();

    // Поездки тянем следом: их обычно ноль или одна, и задерживать
    // из-за них основные траты незачем.
    await _refreshTripSpending();
  });

  /// Поездки месяца и их траты, чьи даты попали в открытый месяц.
  ///
  /// Оплата может пройти раньше бронирования или позже самой поездки.
  /// Сохраняем только полный месяц, чтобы сбой не занулил расходы.
  Future<void> _refreshTripSpending() async {
    if (_creatingPayments.isNotEmpty) return;
    final revision = session.tripIdsChanged.value;
    final key = _tripKey;
    bool stale() => _tripKey != key || pendingWrites > 0 ||
        _creatingPayments.isNotEmpty || session.tripIdsChanged.value != revision;
    try {
      final data = await api.get(
        '/budget/events',
        query: {'year': '${_month.year}', 'month': '${_month.month}', 'with_payments': 'true'},
      );
      if (_tripKey != key) return;
      final bundled = data is Map && data['expenses'] is List;
      final events = bundled ? data['events'] : data;
      if (events is! List) throw ApiException('Нет списка поездок');
      final byId = <int, Trip>{};
      for (final raw in events) {
        final t = Trip.fromJson(Map<String, dynamic>.from(raw));
        byId[t.id] = t;
      }
      final selected = byId.keys.toSet();
      final payments = <int, List<dynamic>>{};
      if (bundled) {
        for (final e in data['expenses']) {
          (payments[asInt(e['trip_id'])] ??= []).add(e);
        }
      } else {
        // Старый API фильтрует по датам маршрута. До обновления сервера
        // добираем оплаченные поездки, ограничивая число одновременных запросов.
        if (session.userId != null) {
          final all = await api.get('/trips');
          if (_tripKey != key) return;
          if (all is! List) throw ApiException('Нет списка поездок');
          for (final raw in all) {
            final t = Trip.fromJson(Map<String, dynamic>.from(raw));
            byId.putIfAbsent(t.id, () => t);
          }
        }
        final ids = byId.values.where((t) => selected.contains(t.id) || t.actualTotal != 0).map((t) => t.id).toList();
        for (int i = 0; i < ids.length; i += 4) {
          if (_tripKey != key) return;
          await Future.wait(
            ids.skip(i).take(4).map((id) async {
              final paid = await api.get('/trips/$id/expenses');
              if (paid is! List) throw ApiException('Нет списка оплат');
              payments[id] = paid;
            }),
          );
        }
      }

      if (_tripKey != key) return;
      final collected = <TripSpending>[];
      final seen = <(int, int)>{};
      for (final trip in byId.values) {
        for (final item in payments[trip.id] ?? const []) {
          final expense = TripExpense.fromJson(Map<String, dynamic>.from(item));
          if (!expense.isPaid || !seen.add((trip.id, expense.id))) continue; // только план, денег ещё не было

          final date = parseDate(expense.date);
          if (date == null) continue;
          if (date.year != _month.year || date.month != _month.month) continue;

          selected.add(trip.id);
          if (trip.parentId != null) selected.add(trip.parentId!);
          collected.add(TripSpending(tripId: trip.id, tripName: trip.name, tripEmoji: trip.emoji, expense: expense));
        }
      }

      if (stale()) return;
      final trips = byId.values.where((t) => selected.contains(t.id)).toList();
      await writeCache(_eventsKey, trips.map((t) => t.toJson()).toList(), fromServer: true);
      if (stale()) return;
      await writeCache(key, collected.map((t) => t.toJson()).toList(), fromServer: true);
      if (stale()) return;
      _tripSpending = collected;
      _events = trips;
    } on ApiException {
      if (_tripKey == key) throw ApiException('Поездки не обновились. Итог может быть неполным');
    }
  }

  Future<void> shiftMonth(int delta) async {
    _month = DateTime(_month.year, _month.month + delta);
    await load();
  }

  Future<void> _saveExpenses() => writeCache(_expKey, _expenses.map((e) => e.toJson()).toList());

  Future<void> _saveCategories() => writeCache(_catKey, _categories.map((c) => c.toJson()).toList());

  // ─── Траты ──────────────────────────────────────────────────────────

  Future<void> addExpense({
    required int amount,
    DateTime? date,
    int? categoryId,
    String? note,
    String? merchant,
  }) async {
    if (amount <= 0) return;
    final dateStr = ymd(date ?? DateTime.now());

    final temp = Expense(
      id: LocalFirstRepository.nextTempId(),
      date: dateStr,
      amount: amount,
      categoryId: categoryId,
      note: note,
      merchant: merchant,
    );
    _expenses = [temp, ..._expenses];
    notifyListeners();
    await _saveExpenses();

    final created = await push(
      () => api.post(
        '/budget/expenses',
        body: {'date': dateStr, 'amount': amount, 'category_id': ?categoryId, 'note': ?note, 'merchant': ?merchant},
      ),
    );
    if (created is Map) {
      final real = Expense.fromJson(Map<String, dynamic>.from(created));
      _expenses = _expenses.map((e) => e.id == temp.id ? real : e).toList();
      notifyListeners();
      await _saveExpenses();
    }
  }

  Future<void> updateExpense(
    Expense expense, {
    int? amount,
    int? amountCents,
    String? note,
    int? categoryId,
    String? merchant,
    DateTime? date,
  }) async {
    final dateStr = date == null ? null : ymd(date);
    if (LocalLedger.owns(expense.id)) {
      session.ledger.updateExpense(
        expense.copyWith(
          amount: amount,
          amountCents: amountCents,
          note: note,
          categoryId: categoryId,
          merchant: merchant,
          date: dateStr,
        ),
      );
      return;
    }
    _expenses = _expenses
        .map(
          (e) => e.id == expense.id
              ? e.copyWith(amount: amount, note: note, categoryId: categoryId, merchant: merchant, date: dateStr)
              : e,
        )
        // Трату перенесли в другой месяц — из этого она уходит.
        .where((e) => _inMonth(e.date))
        .toList();
    notifyListeners();
    await _saveExpenses();

    if (LocalFirstRepository.isTemp(expense.id)) return;
    await push(
      () => api.patch(
        '/budget/expenses/${expense.id}',
        body: {'amount': ?amount, 'note': ?note, 'category_id': ?categoryId, 'merchant': ?merchant, 'date': ?dateStr},
      ),
    );
  }

  bool _inMonth(String date) {
    final d = parseDate(date);
    return d != null && d.year == _month.year && d.month == _month.month;
  }

  // ─── Траты поездок прямо из бюджета ────────────────────────────────
  //
  // Трата поездки живёт в trip_expenses, а не в budget_expenses, — как на
  // сайте, когда в форме траты выбрана поездка. Здесь меняем её на сервере
  // и сразу у себя, чтобы блок поездок и список трат обновились мгновенно.

  /// Подпись поездки для трат: «Вкусная еда · Тбилиси» у города.
  String tripLabelOf(int tripId, {String fallback = ''}) {
    Trip? find(int? id) {
      for (final t in [..._events, ...session.ledger.trips]) {
        if (t.id == id) return t;
      }
      return null;
    }

    final trip = find(tripId);
    if (trip == null) return fallback;
    final parent = find(trip.parentId);
    return parent == null ? trip.name : '${parent.name} · ${trip.name}';
  }

  /// Поездка (или её группа) должна быть в списке месяца, иначе её трата
  /// не попадёт в блок поездок.
  void _ensureEvent(Trip trip, Trip? parent) {
    final ids = _events.map((t) => t.id).toSet();
    _events = [..._events, if (parent != null && !ids.contains(parent.id)) parent, if (!ids.contains(trip.id)) trip];
  }

  Future<void> _saveTripState() async {
    final key = _eventsKey;
    await writeCache(_tripKey, _tripSpending.map((t) => t.toJson()).toList());
    if (key == _eventsKey) await writeCache(key, _events.map((t) => t.toJson()).toList());
  }

  // Reflect a budget edit in the cached trip immediately, even offline.
  // Keep all other days, including payments outside the open month.
  Future<void> _projectPayment(TripExpense? old, TripExpense? next) async {
    final tripId = (old ?? next!).tripId;
    final key = cacheKey('trip::$tripId::expenses');
    final previous = readCache(key);
    if (previous.isNotEmpty || next != null) {
      await writeCache(key, [
        for (final row in previous)
          if (row['id'] != old?.id && row['id'] != next?.id) row,
        if (next != null) next.toJson(),
      ]);
    }
    if (key != cacheKey('trip::$tripId::expenses')) return;
    final delta = (next?.amount ?? 0) - (old?.amount ?? 0);
    final listKey = cacheKey('trips');
    final trips = readCache(listKey);
    if (delta != 0 && trips.any((row) => row['id'] == tripId)) {
      for (final row in trips) {
        if (row['id'] == tripId) row['actual_total'] = asInt(row['actual_total']) + delta;
      }
      await writeCache(listKey, trips);
    }
    if (listKey == cacheKey('trips')) session.tripIdsChanged.value++;
  }

  Future<void> addTripExpense({
    required Trip trip,
    Trip? parent,
    required int amount,
    int? amountCents,
    required DateTime date,
    String category = '',
    String note = '',
  }) async {
    if ((amountCents ?? amount * 100) <= 0) return;
    final dateStr = ymd(date);
    if (LocalLedger.owns(trip.id)) {
      session.ledger.addTravel(
        trip.id,
        amount: amount,
        amountCents: amountCents,
        date: dateStr,
        category: category,
        note: note,
      );
      return;
    }
    final owner = session.userId;
    if (owner == null) return;
    final tripId = TripAliases.trip(owner, trip.id);
    if (tripId != trip.id) trip = Trip.fromJson({...trip.toJson(), 'id': tripId});
    final temp = TripExpense(
      id: LocalFirstRepository.nextTempId(),
      tripId: trip.id,
      date: dateStr,
      amount: amount,
      category: category,
      note: note,
    );
    final ref = '${temp.id}:${LifeStore.newId()}';
    final path = '/trips/$tripId/expenses';
    _creatingPayments.add(ref);
    try {
      if (_inMonth(dateStr)) {
        _ensureEvent(trip, parent);
        _tripSpending = [
          ..._tripSpending,
          TripSpending(tripId: tripId, tripName: trip.name, tripEmoji: trip.emoji, expense: temp),
        ];
        notifyListeners();
        if (owner != session.userId) return;
        await _saveTripState();
      }
      if (owner != session.userId) return;
      await _projectPayment(null, temp);
      if (owner != session.userId) return;
      final created = await push(
        () => api.post(
          path,
          body: {'client_ref': ref, 'date': dateStr, 'amount': amount, 'category': category, 'note': note},
        ),
      );
      // The user may have edited or deleted this payment while POST was in flight.
      // Adopt only its ID, just like an offline replay, and keep both caches current.
      if (owner != session.userId || created is! Map || created['id'] is! int) return;
      if (!await TripAliases.record(owner, TripAliases.resolve(owner, path), ref, created['id'])) return;
      if (owner != session.userId) return;
      session.tripIdsChanged.value++;
      session.tripPaymentsChanged.value++;
    } finally {
      _creatingPayments.remove(ref);
    }
  }

  Future<void> updateTripExpense(
    TripSpending spending, {
    int? amount,
    int? amountCents,
    String? category,
    String? note,
    DateTime? date,
  }) async {
    final dateStr = date == null ? null : ymd(date);
    final updated = spending.expense.copyWith(
      amount: amount,
      amountCents: amountCents,
      category: category,
      note: note,
      date: dateStr,
    );
    if (LocalLedger.owns(spending.tripId)) {
      session.ledger.updateTravel(updated);
      return;
    }
    _tripSpending = _tripSpending
        .map(
          (t) => t.expense.id == spending.expense.id
              ? TripSpending(tripId: t.tripId, tripName: t.tripName, tripEmoji: t.tripEmoji, expense: updated)
              : t,
        )
        .where((t) => _inMonth(t.expense.date))
        .toList();
    notifyListeners();
    await _saveTripState();

    await _projectPayment(spending.expense, updated);
    await push(
      () => api.patch(
        '/trip-expenses/${spending.expense.id}',
        body: {'amount': ?amount, 'category': ?category, 'note': ?note, 'date': ?dateStr},
      ),
    );
  }

  Future<void> removeTripExpense(TripSpending spending) async {
    if (LocalLedger.owns(spending.tripId)) {
      session.ledger.removeTravel(spending.expense.id);
      return;
    }
    final backup = _tripSpending;
    _tripSpending = _tripSpending.where((t) => t.expense.id != spending.expense.id).toList();
    notifyListeners();
    await _saveTripState();

    await _projectPayment(spending.expense, null);
    await push(() => api.delete('/trip-expenses/${spending.expense.id}'), rollback: () => _tripSpending = backup);
    if (identical(_tripSpending, backup)) {
      await _projectPayment(null, spending.expense);
      await _saveTripState();
    }
  }

  Future<void> removeExpense(Expense expense) async {
    if (LocalLedger.owns(expense.id)) {
      session.ledger.removeExpense(expense.id);
      return;
    }
    final backup = _expenses;
    _expenses = _expenses.where((e) => e.id != expense.id).toList();
    notifyListeners();
    await _saveExpenses();

    if (LocalFirstRepository.isTemp(expense.id)) return;
    await push(() => api.delete('/budget/expenses/${expense.id}'), rollback: () => _expenses = backup);
  }

  // ─── Категории ──────────────────────────────────────────────────────

  Future<void> addCategory(String name, {String emoji = '💰', int planMonthly = 0}) async {
    final name0 = name.trim();
    if (name0.isEmpty) return;

    final temp = BudgetCategory(
      id: LocalFirstRepository.nextTempId(),
      name: name0,
      emoji: emoji,
      planMonthly: planMonthly,
    );
    _categories = [..._categories, temp];
    notifyListeners();
    await _saveCategories();

    final created = await push(
      () => api.post('/budget/categories', body: {'name': name0, 'emoji': emoji, 'plan_monthly': planMonthly}),
    );
    if (created is Map) {
      final real = BudgetCategory.fromJson(Map<String, dynamic>.from(created));
      _categories = _categories.map((c) => c.id == temp.id ? real : c).toList();
      notifyListeners();
      await _saveCategories();
    }
  }

  Future<void> updateCategory(BudgetCategory category, {String? name, String? emoji, int? planMonthly}) async {
    _categories = _categories
        .map((c) => c.id == category.id ? c.copyWith(name: name, emoji: emoji, planMonthly: planMonthly) : c)
        .toList();
    notifyListeners();
    await _saveCategories();

    if (LocalFirstRepository.isTemp(category.id)) return;
    await push(
      () => api.patch(
        '/budget/categories/${category.id}',
        body: {'name': ?name, 'emoji': ?emoji, 'plan_monthly': ?planMonthly},
      ),
    );
  }

  /// Стереть все траты открытого месяца. Категории и планы остаются.
  Future<void> clearMonth() async {
    session.ledger.clearMonth(_period);
    final backup = _expenses;
    _expenses = [];
    notifyListeners();
    await _saveExpenses();

    await push(
      () => api.delete('/budget/expenses/month', query: {'year': '${_month.year}', 'month': '${_month.month}'}),
      rollback: () => _expenses = backup,
    );
  }

  Future<void> removeCategory(BudgetCategory category) async {
    final backup = _categories;
    _categories = _categories.where((c) => c.id != category.id).toList();
    notifyListeners();
    await _saveCategories();

    if (LocalFirstRepository.isTemp(category.id)) return;
    await push(() => api.delete('/budget/categories/${category.id}'), rollback: () => _categories = backup);
  }
}
