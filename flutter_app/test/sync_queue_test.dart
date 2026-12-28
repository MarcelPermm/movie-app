import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/core/sync_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session);
  final sent = <String>[];
  final started = Completer<void>();
  final resume = Completer<void>();
  int? failure;
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    sent.add(path);
    if (!started.isCompleted) started.complete();
    await resume.future;
    if (failure != null) throw ApiException('retry', statusCode: failure);
    return {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  late Session session;
  late _Api api;
  Future<void> save(String path) => SyncQueue.enqueue(
    PendingOp(method: 'POST', path: path),
    user: session.userId,
  );

  setUp(() async {
    await LocalStore.clear();
    session = Session(ledger: LocalLedger(read: (_) => null));
    await session.signIn({'id': 7});
    api = _Api(session);
    addTearDown(api.dispose);
  });

  test(
    'concurrent enqueue survives and two readers await the same flush',
    () async {
      await save('/first');
      final first = SyncQueue.flush(api);
      await api.started.future;
      final second = SyncQueue.flush(api);
      expect(identical(first, second), isTrue);
      await save('/second');
      api.resume.complete();
      await first;
      expect(api.sent, ['/first', '/second']);
      expect(SyncQueue.pendingFor(7), 0);
    },
  );

  test(
    'pending write belongs to its account across logout, even mid-flight',
    () async {
      await save('/one');
      await save('/later');
      final first = SyncQueue.flush(api);
      await api.started.future;
      await session.signOut();
      await session.signIn({'id': 8});
      await save('/another-user');
      api.resume.complete();
      await first;
      expect(SyncQueue.pendingFor(7), 1);
      await SyncQueue.flush(api);
      expect(api.sent, ['/one', '/another-user']);
      await session.signOut();
      await session.signIn({'id': 7});
      await SyncQueue.flush(api);
      expect(api.sent.last, '/later');
    },
  );

  test(
    'transient failures keep the legacy queue and later writes in order',
    () async {
      await LocalStore.writeList('sync::outbox', [
        PendingOp(method: 'POST', path: '/before').toJson(),
      ]);
      await save('/later');
      api.resume.complete();
      for (final status in [429, 503]) {
        api.failure = status;
        await SyncQueue.flush(api);
        expect(SyncQueue.pendingFor(7), 2);
      }
      api.failure = null;
      await SyncQueue.flush(api);
      expect(api.sent, ['/before', '/before', '/before', '/later']);
      expect(SyncQueue.pendingFor(7), 0);
    },
  );
}
