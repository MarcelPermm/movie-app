import 'package:flutter/foundation.dart';

import 'local_store.dart';
import 'local_ledger.dart';

/// Текущий пользователь. Хранится локально, переживает перезапуск приложения.
///
/// Для синхронизации выписки сервер отдельно проверяет билет устройства.
/// Билет хранится отдельно от общих настроек.
class Session extends ChangeNotifier {
  final LocalLedger ledger;
  final tripIdsChanged = ValueNotifier<int>(0);
  final tripPaymentsChanged = ValueNotifier<int>(0);
  final budgetStatus = ValueNotifier<String>('Обновить бюджет');
  final syncProblems = ValueNotifier<Set<String>>({});
  String? budgetTicket;
  Future<void> Function(Set<String>)? refreshSections;
  Future<void> syncAll() async {
    final owner = userId;
    await syncBudget?.call();
    if (owner == null || owner != userId) return;
    try {
      await refreshSections?.call({'cinema', 'money', 'tasks', 'notes', 'goals', 'books', 'wishlist'});
    } catch (_) {
      if (owner == userId) budgetStatus.value = 'Часть данных не обновилась · повторить';
    }
  }

  Future<void> Function()? syncBudget;
  Future<void> Function()? endBudgetSession;
  Session({LocalLedger? ledger}) : ledger = ledger ?? LocalLedger();

  static const _key = 'session::user';

  int? _userId;
  String? _username;
  String? _displayName;

  int? get userId => _userId;
  String? get username => _username;
  String? get displayName => _displayName;
  bool get isLoggedIn => _userId != null;

  /// Восстановить сессию из локального хранилища при старте.
  void restore() {
    final saved = LocalStore.readMap(_key);
    if (saved == null) return;
    _userId = saved['id'] as int?;
    _username = saved['username'] as String?;
    _displayName = saved['display_name'] as String?;
    LocalStore.bind(_userId);
    ledger.open(_userId);
    notifyListeners();
  }

  Future<void> signIn(Map<String, dynamic> user) async {
    syncProblems.value = {};
    budgetTicket = user['budget_session'] as String?;
    _userId = user['id'] as int?;
    _username = user['username'] as String?;
    _displayName = user['display_name'] as String?;
    LocalStore.bind(_userId);
    ledger.open(_userId);
    await LocalStore.writeMap(_key, {'id': _userId, 'username': _username, 'display_name': _displayName});
    notifyListeners();
  }

  /// Выход стирает и сессию, и весь локальный кэш —
  /// иначе следующий пользователь увидит чужие фильмы.
  Future<void> signOut() async {
    final cleanup = endBudgetSession?.call();
    syncProblems.value = {};
    budgetTicket = null;
    _userId = null;
    _username = null;
    _displayName = null;
    LocalStore.bind(null);
    ledger.open(null);
    await LocalStore.clearSession();
    await cleanup;
    notifyListeners();
  }
}
