import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// Локальное хранилище — «маленькая база на устройстве».
///
/// Хранит JSON-снимки серверных данных и время их последнего обновления.
/// Чтение синхронное и мгновенное: экраны рисуются из кэша до того,
/// как уйдёт хоть один сетевой запрос.
///
/// Сейчас под капотом shared_preferences (localStorage в вебе,
/// нативное key-value на Android/Windows). Интерфейс намеренно узкий,
/// чтобы позже подменить его на SQLite без правок в остальном коде.
class LocalStore {
  static bool get ready => _prefs != null;
  static final progressChanged = ValueNotifier<int>(0);
  static final progressInstalled = ValueNotifier<int>(0);
  static const deviceKeys = ['games::stars','games::best','games::word-day','app::theme'];
  static final ownerChanged = ValueNotifier<int>(0);
  static int? _owner;
  static int? get activeOwner => _owner;
  static String _scoped(String key) =>
      _owner != null && deviceKeys.contains(key) ? '$key::u$_owner' : key;

  /// Migrate the old unscoped game records once to the signed-in profile.
  static void bind(int? user) {
    if (_owner != user) {
      _dropViews();
      _owner = user;
      ownerChanged.value++;
    }
    if (user == null || _prefs == null) return;
    for (final key in deviceKeys) {
      final raw = _p.getString(key);
      if (raw == null || _p.containsKey(_scoped(key))) continue;
      _p.setString(_scoped(key),raw).then((ok) {
        if (ok && _p.getString(key) == raw) _p.remove(key);
      });
    }
  }

  static void _changed(String key) {
    if (RegExp(r'^(?:reading|practice|organizer|academy|study::(?:en|es)|games::(?:stars|best|word-day)|app::theme)::u[0-9]+$').hasMatch(key)) {
      progressChanged.value++;
    }
  }
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static SharedPreferences get _p {
    final p = _prefs;
    if (p == null) {
      throw StateError('LocalStore.init() должен быть вызван до использования');
    }
    return p;
  }

  // ─── Списки объектов ────────────────────────────────────────────────

  /// Мгновенное чтение закэшированного списка. null — кэша ещё нет.
  static List<Map<String, dynamic>>? readList(String key) {
    final raw = _p.getString(_scoped(key));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      // Повреждённый кэш не должен ронять приложение — просто считаем, что его нет.
      return null;
    }
  }

  /// [fromServer] — данные только что пришли с сервера, значит это и есть
  /// момент последней синхронизации. Локальные правки отметку не двигают:
  /// иначе своя же оценка «продлевала» бы свежесть кэша и откладывала
  /// следующий поход за чужими изменениями.
  static Future<void> writeList(String key, List<dynamic> value, {bool fromServer = false, bool installing = false}) async {
    key=_scoped(key);
    final ok=await _p.setString(key, jsonEncode(value));
    if (!ok) throw StateError('Не удалось сохранить список');
    if (!installing) _changed(key);
    if (fromServer) await _touch(key);
  }

  // ─── Отдельные объекты ──────────────────────────────────────────────

  // Cache only derived read views for the signed-in profile. Each view
  // supplies a private token. Checking the actual string also covers
  // externally installed data and failed preference writes rolled back.
  static final _views = <Object, Object>{};
  static String? _source;
  static void _dropViews() {
    _source = null;
    _views.clear();
  }

  static T organizerView<T extends Object>(Object token, T Function(Map<String, dynamic>) select) {
    if (!ready || _owner == null) return select(const {});
    final key = 'organizer::u$_owner';
    final source = _p.getString(key);
    if (!identical(_source, source)) {
      _dropViews();
      _source = source;
    }
    return _views.putIfAbsent(token, () => select(readMap(key) ?? const {})) as T;
  }

  static Map<String, dynamic>? readMap(String key) {
    final raw = _p.getString(_scoped(key));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeMap(
    String key,
    Map<String, dynamic> value, {
    bool fromServer = false,
    bool requireSuccess = false,
    bool installing = false,
  }) async {
    key=_scoped(key);
    if (key == 'organizer::u$_owner') _dropViews();
    final before = requireSuccess ? _p.getString(key) : null;
    final encoded = jsonEncode(value);
    try {
      final ok = await _p.setString(key, encoded);
      if (!ok && requireSuccess) throw StateError('Не удалось записать данные на устройство');
    } catch (_) {
      // SharedPreferences changes the in-memory value before flushing it.
      // Restore it only if a later write has not already replaced this one.
      if (requireSuccess && _p.getString(key) == encoded) {
        try {
          if (before == null) {
            await _p.remove(key);
          } else {
            await _p.setString(key, before);
          }
        } catch (_) {
          // Report the original failure even if the disk remains unavailable.
        }
      }
      rethrow;
    }
    if (!installing) _changed(key);
    if (fromServer) await _touch(key);
  }

  static Future<void> remove(String key) async {
    if (key == 'organizer::u$_owner') _dropViews();
    await _p.remove(key);
    await _p.remove(_syncKey(key));
  }

  /// Оставить из ключей, содержащих [marker], только [keep] самых свежих.
  ///
  /// Для кэшей «по штуке на объект» (карточки фильмов, сезоны): иначе они
  /// растут с каждым открытым фильмом, а хранилище на Windows и в вебе
  /// при каждой записи сохраняется целиком.
  static Future<void> prune(String marker, {required int keep}) async {
    final keys = _p.getKeys().where((k) => k.contains(marker) && !k.endsWith('::synced_at')).toList();
    if (keys.length <= keep) return;
    int age(String k) => _p.getInt(_syncKey(k)) ?? 0;
    keys.sort((a, b) => age(b).compareTo(age(a)));
    for (final k in keys.skip(keep)) {
      await remove(k);
    }
  }

  /// Стереть все настройки и кэш.
  static Future<void> clear() {
    _dropViews();
    _owner=null;
    return _p.clear();
  }

  static List<String> tripBudgetCaches(int owner) => _p.getKeys().where((key) =>
      (key.startsWith('cache::budget::trips::') || key.startsWith('cache::budget::events::')) &&
      key.endsWith('::u$owner')).toList();

  static Map<String,dynamic> budgetPlans(int user) => {
    for(final key in _p.getKeys())
      if(key.startsWith('budgetPlans::')&&key.endsWith('::u$user')&&key.split('::').length==3)
        key.split('::')[1]:readMap(key)??<String,dynamic>{}
  };

  /// Курсы, словарь и месячные лимиты хранятся на устройстве. Выход
  /// сбрасывает сессию и кэш, но оставляет эти данные для следующего входа.
  static Future<void> clearSession() async {
    _dropViews();
    final personal = RegExp(r'^(?:episode-(?:parallel|twin)|localPostcard--?[0-9]+|tripAliases|tripMemories|tripWallet|diaryDrafts|diaryHidden|reading|practice|organizer|academy|study::(?:en|es)|budgetPlans::\d{4}-\d{2}|sync::outbox|games::(?:stars|best|word-day)|app::theme|progressBase|accountChanges)::u[0-9]+$');
    final keys = _p.getKeys();
    if (!keys.any(personal.hasMatch)) return clear();
    await Future.wait(keys.where((k) => !personal.hasMatch(k)).map(_p.remove));
  }

  // ─── Время последнего ответа сервера ────────────────────────────────

  static String _syncKey(String key) => '$key::synced_at';

  static Future<void> invalidate(int user, Set<String> groups) async {
    const families = {
      'money': ['budget::','trip::','trips::','wrapped::'],
      'cinema': ['watchlist::','dismissed::','watched::','actors::','tv_','progress::','wrapped::','profile::'],
      'tasks': ['tasks::'], 'goals':['goals::'], 'notes':['notebook::'],
      'books':['books::read','books::wishlist','wrapped::'], 'wishlist':['wishlist::'],
    };
    final heads=groups.expand((g)=>families[g]??const <String>[]).map((p)=>'cache::$p').toList();
    final stale=_p.getKeys().where((k)=>k.endsWith('::u$user::synced_at') && heads.any(k.startsWith));
    await Future.wait(stale.map(_p.remove));
  }

  static Future<void> _touch(String key) => _p.setInt(_syncKey(key), DateTime.now().millisecondsSinceEpoch);

  static DateTime? syncedAt(String key) {
    final ms = _p.getInt(_syncKey(key));
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Свежесть считается от последнего ответа сервера, а не от последней
  /// правки на устройстве. На этом строится «раз в 30 минут»: чаще в сеть
  /// не ходим, но и реже — тоже, сколько бы своих правок ни сделали.
  static bool isFresh(String key, Duration maxAge) {
    final at = syncedAt(key);
    if (at == null) return false;
    return DateTime.now().difference(at) < maxAge;
  }
}
