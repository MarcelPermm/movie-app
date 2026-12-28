import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'http_factory.dart';
import 'local_ledger.dart';
import 'local_store.dart';
import 'progress_sync.dart';
import 'session.dart';

typedef LedgerDocument = Map<String, dynamic>;

class SyncConflict implements Exception {
  const SyncConflict();
}

bool _equal(dynamic a, dynamic b) {
  if (a is List && b is List) {
    return a.length == b.length &&
        a.asMap().entries.every((e) => _equal(e.value, b[e.key]));
  }
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.entries.every(
          (e) => b.containsKey(e.key) && _equal(e.value, b[e.key]),
        );
  }
  return a == b;
}

/// A deletion is a change, not a missing cache. An expense moved to a trip
/// retains its id. Never count both representations or overwrite concurrent edits.
LedgerDocument mergeLedger(
  int user,
  LedgerDocument? base,
  LedgerDocument local,
  LedgerDocument remote,
) {
  Map<String, dynamic> flatten(LedgerDocument? d) {
    if (d == null) return {};
    return {
      for (final group in ['expenses', 'trips', 'travel'])
        for (final r in d[group])
          '${r['id']}': {
            'group': group,
            'row': group == 'trips'
                ? (Map<String, dynamic>.of(r)..remove('actual_total'))
                : r,
          },
      if ((d['review'] as List).isNotEmpty) 'review': d['review'],
      for (final e in (d['plans'] as Map).entries)
        for (final c in (e.value as Map).entries)
          'plan/${e.key}/${c.key}': c.value,
    };
  }

  final before = flatten(base), here = flatten(local), there = flatten(remote);
  final out = <String, dynamic>{
    'user': user,
    'version': 1,
    'expenses': [],
    'travel': [],
    'trips': [],
    'review': [],
    'plans': <String, dynamic>{},
  };
  for (final k in {...there.keys, ...here.keys, ...before.keys}) {
    final l = here[k], r = there[k], b = before[k];
    if (!_equal(l, r) && !_equal(l, b) && !_equal(r, b)) {
      throw const SyncConflict();
    }
    final next = _equal(l, b) ? r : l;
    if (next == null) continue;
    if (k == 'review') {
      out[k] = next;
    } else if (k.startsWith('plan/')) {
      final parts = k.split('/');
      (out['plans'][parts[1]] ??= <String, dynamic>{})[parts[2]] = next;
    } else {
      out[next['group']].add(next['row']);
    }
  }
  for (final month in (out['plans'] as Map).values) {
    final seen = <String>{};
    for (final ids in (month as Map).keys) {
      if ((ids as String).split(',').any((i) => !seen.add(i))) {
        throw const SyncConflict();
      }
    }
  }
  try {
    return LocalLedger.normalize(user, out);
  } on FormatException {
    throw const SyncConflict();
  }
}

class _SyncFailure implements Exception {
  final int status;
  const _SyncFailure(this.status);
}

class AccountSync {
  final Session session;
  final http.Client client;
  final FlutterSecureStorage storage;
  AccountSync(
    this.session, {
    http.Client? httpClient,
    this.storage = const FlutterSecureStorage(),
  }) : client = httpClient ?? createHttpClient();

  bool _busy = false, _pending = false, _applying = false, _closed = false;
  int _epoch = 0;
  int _budgetRevision = -1;
  Timer? _debounce, _periodic;
  String _key(int user) => 'monkey-budget-$user';

  void start() {
    session.syncBudget = refresh;
    session.endBudgetSession = _end;
    session.addListener(_account);
    session.ledger.addListener(_changed);
    LocalStore.progressChanged.addListener(_changed);
    _periodic = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
    _account();
  }

  void dispose() {
    _closed = true;
    _epoch++;
    _debounce?.cancel();
    _periodic?.cancel();
    session.removeListener(_account);
    session.ledger.removeListener(_changed);
    LocalStore.progressChanged.removeListener(_changed);
    session.syncBudget = null;
    session.endBudgetSession = null;
    client.close();
  }

  void _account() {
    _epoch++;
    _budgetRevision = -1;
    _debounce?.cancel();
    session.budgetStatus.value = 'Обновить данные';
    unawaited(refresh());
  }

  void _changed() {
    if (_applying) return;
    session.budgetStatus.value = 'Есть изменения · синхронизировать';
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 650), refresh);
  }

  Future<void> _end() async {
    _epoch++;
    final uid = session.userId, token = session.budgetTicket;
    if (uid != null) {
      try {
        await storage.delete(key: _key(uid));
      } catch (_) {}
    }
    if (token != null) {
      try {
        await _request(
          'DELETE',
          '/budget/cloud/session',
          token: token,
        ).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  Future<LedgerDocument> _request(
    String verb,
    String path, {
    String? token,
    LedgerDocument? body,
  }) async {
    final url = Uri.parse('${Config.apiBaseUrl}$path');
    if (url.scheme != 'https' &&
        !['127.0.0.1', 'localhost'].contains(url.host)) {
      throw const _SyncFailure(400);
    }
    final req = http.Request(verb, url)..followRedirects = false;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json; charset=utf-8';
      req.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final response = await client.send(req).timeout(Config.requestTimeout);
    final data = await response.stream.toBytes().timeout(Config.requestTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _SyncFailure(response.statusCode);
    }
    return data.isEmpty ? {} : jsonDecode(utf8.decode(data)) as LedgerDocument;
  }

  Future<void> _sections(
    int user,
    LedgerDocument changes,
    bool Function() current,
  ) async {
    final key = 'accountChanges::u$user';
    final saved = LocalStore.readMap(key) ?? {};
    final pending = {
      for (final k in changes.keys)
        if (saved[k] != changes[k]) k,
    };
    final callback = session.refreshSections;
    if (pending.isEmpty || callback == null || !current()) return;
    await callback(pending);
    if (current()) {
      await LocalStore.writeMap(key, changes, requireSuccess: true);
    }
  }

  Future<void> refresh() async {
    final uid = session.userId, epoch = _epoch;
    if (uid == null || _closed) return;
    if (_busy) {
      _pending = true;
      return;
    }
    _busy = true;
    bool current() => !_closed && _epoch == epoch && uid == session.userId;
    final status = session.budgetStatus;
    final ledger = session.ledger;
    try {
      if (ledger.readError) {
        status.value = 'Ошибка чтения · повторить';
        return;
      }
      status.value = 'Синхронизация…';
      var token = session.budgetTicket;
      if (token == null) {
        try {
          token = await storage.read(key: _key(uid));
        } catch (_) {}
      }
      if (!current()) return;
      if (token == null) {
        // Upgrade legacy passwordless sessions using the normal login endpoint.
        // Accounts with a password must sign in again when the session expires.
        if (session.username == null || session.username!.isEmpty) {
          throw const _SyncFailure(401);
        }
        final auth = await _request(
          'POST',
          '/auth/login',
          body: {
            'username': session.username,
            'password': '',
            'budget_sync': true,
          },
        );
        if (!current()) return;
        if (auth['id'] != uid) throw const _SyncFailure(401);
        token = auth['budget_session'] as String?;
        if (token == null) throw const _SyncFailure(404);
      }
      if (session.budgetTicket != token || _savedEpoch != epoch) {
        session.budgetTicket = token;
        try {
          await storage.write(key: _key(uid), value: token);
          _savedEpoch = epoch;
        } catch (_) {}
      }
      if (!current()) return;
      for (int attempt = 0; attempt < 3; attempt++) {
        final progress = ProgressStore(uid);
        final anchor = progress.base;
        final previous = anchor?['document'] as LedgerDocument?;
        final known = previous == null ? -1 : anchor!['revision'] as int;
        final reply = await _request(
          'GET',
          '/budget/cloud?include_progress=true&known_budget=$_budgetRevision&known_progress=$known',
          token: token,
        );
        if (!current()) return;
        if (reply['user'] != uid) throw const _SyncFailure(401);
        final revision = reply['revision'] as int;
        final doc = revision == _budgetRevision && reply['document'] == null
            ? ledger.base
            : reply['document'] as LedgerDocument?;
        if ((revision == 0) != (doc == null)) throw const FormatException();
        final remote = doc == null ? null : LocalLedger.normalize(uid, doc);
        final generation = ledger.generation;
        final plans = LocalStore.budgetPlans(uid);
        final here = ledger.snapshot(plans);
        if (remote == null && ledger.base != null) throw const SyncConflict();
        final merged = remote == null
            ? here
            : mergeLedger(uid, ledger.base, here, remote);
        int savedRevision = revision;
        if (!_equal(merged, remote)) {
          try {
            final saved = await _request(
              'PUT',
              '/budget/cloud',
              token: token,
              body: {'revision': revision, 'document': merged},
            );
            savedRevision = saved['revision'] as int;
          } on _SyncFailure catch (e) {
            if (e.status == 409 && attempt < 2) continue;
            rethrow;
          }
        }
        if (!current()) return;
        if (ledger.generation != generation ||
            !_equal(LocalStore.budgetPlans(uid), plans)) {
          _pending = true;
          return;
        }
        final newPlans = merged['plans'] as LedgerDocument;
        for (final period in {...plans.keys, ...newPlans.keys}) {
          if (_equal(plans[period], newPlans[period])) continue;
          if (!current()) return;
          final key = 'budgetPlans::$period::u$uid';
          if (newPlans[period] == null) {
            await LocalStore.remove(key);
          } else {
            await LocalStore.writeMap(
              key,
              newPlans[period] as LedgerDocument,
              requireSuccess: true,
            );
          }
        }
        if (!current()) return;
        if (ledger.generation != generation ||
            !_equal(LocalStore.budgetPlans(uid), newPlans)) {
          _pending = true;
          return;
        }
        if (!_equal(ledger.base, merged) || !_equal(here, merged)) {
          _applying = true;
          try {
            ledger.install(uid, merged);
          } finally {
            _applying = false;
          }
        }
        _budgetRevision = savedRevision;
        if (reply.containsKey('progress_revision')) {
          var rev = reply['progress_revision'] as int;
          if (rev < known) throw const SyncConflict();
          final remoteState = rev == known
              ? previous
              : reply['progress'] as LedgerDocument?;
          if (rev > 0 && remoteState == null) throw const FormatException();
          final mine = progress.snapshot();
          final combined = mergeProgress(previous, mine, remoteState ?? {});
          if (!sameProgress(combined, remoteState ?? {})) {
            try {
              final written = await _request(
                'PUT',
                '/budget/cloud/progress',
                token: token,
                body: {'user': uid, 'revision': rev, 'document': combined},
              );
              if (written['user'] != uid) throw const _SyncFailure(401);
              rev = written['revision'] as int;
            } on _SyncFailure catch (e) {
              if (e.status == 409 && attempt < 2) continue;
              rethrow;
            }
          }
          if (!current()) return;
          if (!await progress.install(mine, combined, rev, current)) {
            _pending = current();
            return;
          }
          if (!current()) return;
          await _sections(
            uid,
            reply['changes'] as LedgerDocument? ?? {},
            current,
          );
          if (!current()) return;
        }
        final now = DateTime.now();
        status.value =
            'Обновлено в ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} · повторить';
        return;
      }
    } on SyncConflict {
      if (current()) status.value = 'Конфликт правок · обе версии сохранены';
    } on _SyncFailure catch (e) {
      if (!current()) return;
      if (e.status == 401) {
        session.budgetTicket = null;
        try {
          await storage.delete(key: _key(uid));
        } catch (_) {}
        if (current()) status.value = 'Войдите в аккаунт заново';
      } else {
        status.value = 'База недоступна · повторить';
      }
    } catch (_) {
      if (current()) status.value = 'Не синхронизировано · повторить';
    } finally {
      _busy = false;
      if (_pending) {
        _pending = false;
        unawaited(refresh());
      }
    }
  }

  int? _savedEpoch;
}
