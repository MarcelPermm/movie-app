import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'local_store.dart';
import 'trip_aliases.dart';

/// Одна отложенная запись на сервер.
class PendingOp {
  final String method; // POST / PATCH / PUT / DELETE
  final String path;
  final Map<String, dynamic>? body;
  final Map<String, String>? query;
  final int createdAt;

  PendingOp({
    required this.method,
    required this.path,
    this.body,
    this.query,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toJson() => {
    'method': method,
    'path': path,
    'body': body,
    'query': query,
    'createdAt': createdAt,
  };

  static PendingOp fromJson(Map<String, dynamic> j) => PendingOp(
    method: j['method'] as String,
    path: j['path'] as String,
    body: (j['body'] as Map?)?.cast<String, dynamic>(),
    query: (j['query'] as Map?)?.cast<String, String>(),
    createdAt: j['createdAt'] as int?,
  );
}

/// Очередь исходящих изменений — то, что делает приложение по-настоящему
/// быстрым и работающим офлайн.
///
/// Экран меняет данные локально и мгновенно перерисовывается, а сам запрос
/// кладётся сюда. Очередь разгребается в фоне: при старте, после каждого
/// удачного запроса и при следующей синхронизации. Пользователь не ждёт сеть.
class SyncQueue {
  static const _legacy = 'sync::outbox';
  static String _key(int? owner) =>
      owner == null ? _legacy : '$_legacy::u$owner';
  static final _running = <String, Future<void>>{};

  static List<PendingOp> _read(String key) {
    final raw = LocalStore.readList(key) ?? const [];
    return raw.map(PendingOp.fromJson).toList();
  }

  static Future<void> _write(String key, List<PendingOp> ops) =>
      LocalStore.writeList(key, ops.map((o) => o.toJson()).toList());

  static int pendingFor(int? user) =>
      _read(_key(user)).length + (user == null ? 0 : _read(_legacy).length);

  static Future<void> enqueue(PendingOp op, {required int? user}) async {
    final key = _key(user);
    await _write(key, _read(key)..add(op));
  }

  /// Отправить всё накопившееся по порядку.
  ///
  /// Порядок важен: «добавил в список» должно уйти раньше, чем «удалил из списка».
  /// Повторный вызов ждёт отправку, чтобы чтение не затёрло локальное изменение.
  static Future<void> flush(ApiClient api) {
    final user = api.session.userId;
    final key = _key(user);
    return _running.putIfAbsent(
      key,
      () => _flush(api, user).whenComplete(() {
        _running.remove(key);
      }),
    );
  }

  // A slow create may time out *after* a user has already edited the
  // optimistic row. Resolve that edit's exact parent first, even through
  // expense -> trip. Never send a temporary ID or guess by title or amount.
  static int _nextIndex(List<PendingOp> ops, int? user) {
    for (var start = 0; start < ops.length; start++) {
      var index = start;
      for (var depth = 0; depth <= 2; depth++) {
        final path = TripAliases.resolve(user, ops[index].path);
        if (!TripAliases.isTemporary(path)) return index;
        final parts = path.split('/');
        final prefix = '${parts[2]}:';
        index = ops.indexWhere((candidate) {
          if (candidate.method != 'POST') return false;
          final ref = candidate.body?['client_ref'];
          if (ref is! String || !ref.startsWith(prefix)) return false;
          return parts[1] == 'trips'
              ? candidate.path == '/trips'
              : RegExp(r'^/trips/-?\d+/expenses$').hasMatch(candidate.path);
        });
        if (index < 0) break;
      }
      // The create may still be in flight. Keep this edit queued, but let
      // unrelated writes through until the ID is known.
    }
    return -1;
  }

  static Future<void> _flush(ApiClient api, int? user) async {
    // До разделения очередей старые операции жили только до выхода из аккаунта.
    for (final key in [if (user != null) _legacy, _key(user)]) {
      while (user == api.session.userId) {
        final ops = _read(key);
        if (ops.isEmpty) break;
        final index = _nextIndex(ops, user);
        if (index < 0) break;
        final op = ops[index];
        final owner = op.body?['user_id'];
        if (owner != null && owner.toString() != user.toString()) return;
        try {
          final path = TripAliases.resolve(user, op.path);
          final result = await api.send(
            op.method,
            path,
            body: op.body,
            query: op.query,
            queueOnFailure: false,
          );
          if (op.method == 'POST' && result is Map && result['id'] is int && user != null) {
            final ref = op.body?['client_ref'];
            if (ref is String && await TripAliases.record(user,path,ref,result['id']) &&
                user == api.session.userId) {
              api.session.tripIdsChanged.value++;
              api.session.tripPaymentsChanged.value++;
            }
          }
        } on ApiException catch (e) {
          final status = e.statusCode;
          if (status == null ||
              status >= 500 ||
              const {401, 403, 408, 425, 429}.contains(status)) {
            return;
          }
          debugPrint(
            'SyncQueue: операция отброшена (${e.statusCode}) ${op.method} ${op.path}',
          );
        } catch (e) {
          debugPrint('SyncQueue: отправка отложена (${e.runtimeType})');
          return;
        }
        // За время запроса могли дописать новую операцию или сменить аккаунт.
        final current = _read(key);
        if (current.length <= index ||
            current[index].createdAt != op.createdAt ||
            current[index].method != op.method ||
            current[index].path != op.path) {
          return;
        }
        if (key == _legacy && user != api.session.userId) return;
        current.removeAt(index);
        await _write(key, current);
      }
    }
  }
}
