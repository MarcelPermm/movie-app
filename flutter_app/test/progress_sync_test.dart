import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/academy/progress.dart';
import 'package:movie_app/core/account_sync.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/progress_sync.dart';
import 'package:movie_app/core/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
  });
  test(
    'separate changes, deletion, daily puzzles and records merge by meaning',
    () {
      final merged = mergeProgress(
        {
          'stars': {'a': true},
          'en': {
            'old': {'word': 'old'},
          },
          'best': {'snake': 2},
        },
        {
          'stars': {'b': true},
          'en': {},
          'best': {'snake': 5, 'sudoku1': 61},
          'daily': {
            'day': 3,
            'moves': ['a'],
          },
          'academy': {
            'es': {
              'basic': {
                'scores': {'2': 78},
              },
            },
          },
        },
        {
          'stars': {'a': true, 'c': true},
          'en': {
            'old': {'word': 'old'},
            'new': {'word': 'new'},
          },
          'best': {'snake': 9, 'sudoku1': 74},
          'daily': {'day': 4, 'moves': []},
          'academy': {
            'es': {
              'basic': {
                'scores': {'3': 84},
              },
            },
          },
        },
      );
      expect(merged['en'].keys, ['new']);
      expect(merged['academy']['es']['basic']['scores'], {'2': 78, '3': 84});
      expect(merged['best'], {'snake': 9, 'sudoku1': 61});
      expect(merged['stars'], {'c': true, 'b': true});
      expect(merged['daily']['day'], 4);
    },
  );
  test(
    'a legacy theme and game scores are claimed by one account only',
    () async {
      await LocalStore.writeMap('games::best', {'hoops': 20});
      await LocalStore.writeMap('app::theme', {'id': 'classic'});
      final s = Session(ledger: LocalLedger(read: (_) => null));
      await s.signIn({'id': 5});
      expect(ProgressStore(5).snapshot()['best'], {'hoops': 20});
      await s.signOut();
      await s.signIn({'id': 6});
      expect(ProgressStore(6).snapshot(), isEmpty);
      expect(LocalStore.readMap('games::best'), isNull);
      await s.signOut();
      await s.signIn({'id': 5});
      expect(LocalStore.readMap('games::best'), {'hoops': 20});
    },
  );
  test(
    'desktop to browser to phone, 409 retry, no downloads, revision filter and live UI',
    () async {
      int rev = 0, writes = 0;
      Map<String, dynamic>? profile;
      final empty = {
        'user': 72,
        'version': 1,
        'expenses': [],
        'trips': [],
        'review': [],
        'travel': [],
        'plans': {},
      };
      http.Response ok(Object value) =>
          http.Response.bytes(utf8.encode(jsonEncode(value)), 200);
      for (int device = 0; device < 3; device++) {
        await LocalStore.clear();
        final s = Session(
          ledger: LocalLedger(read: (_) => null, write: (_, d) {}),
        );
        await s.signIn({
          'id': 72,
          'username': 'test',
          'budget_session': 'fake',
        });
        await LocalStore.writeMap('downloads::u72', {'url': 'never-sent'});
        await LocalStore.writeMap('network::direct', {'enabled': true});
        if (device == 0) {
          await LocalStore.writeList('study::en::u72', [
            {'word': 'sky', 'meaning': 'небо', 'missed': true},
          ]);
          await LocalStore.writeMap('academy::u72', {
            'en': {'xp': 45},
          });
          await LocalStore.writeMap('games::stars', {
            'titles': ['golf'],
          });
        }
        final academy = Academy(72);
        final changed = <String>[];
        s.refreshSections = (groups) async => changed.addAll(groups);
        final sync = AccountSync(
          s,
          httpClient: MockClient((req) async {
            expect(req.headers['Authorization'], 'Bearer fake');
            if (req.method == 'GET') {
              final q = req.url.queryParameters;
              expect(q['include_progress'], 'true');
              return ok({
                'user': 72,
                'revision': 1,
                'document': q['known_budget'] == '1' ? null : empty,
                'changes': {'money': 3},
                'progress_revision': rev,
                'progress': q['known_progress'] == '$rev' ? null : profile,
              });
            }
            expect(req.url.path, '/budget/cloud/progress');
            final data = jsonDecode(utf8.decode(req.bodyBytes));
            expect(data['revision'], rev);
            expect(data['user'], 72);
            expect(jsonEncode(data), isNot(contains('never-sent')));
            expect(data['document'].keys, isNot(contains('network::direct')));
            if (writes++ == 0) {
              profile = {
                'best': {'snake': 4},
              };
              rev++;
              return http.Response('', 409);
            }
            profile = data['document'];
            return ok({'user': 72, 'revision': ++rev});
          }),
        );
        sync.start();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await sync.refresh();
        expect(s.budgetStatus.value, startsWith('Обновлено'));
        expect(academy.xp, 45);
        expect(academy.savedCount, 1);
        expect(LocalStore.readMap('games::best')?['snake'], 4);
        expect(LocalStore.readMap('games::stars')?['titles'], ['golf']);
        expect(changed, ['money']);
        if (device == 1) {
          await LocalStore.writeList('study::es::u72', [
            {'word': 'uno', 'meaning': 'один', 'missed': false},
          ]);
          await sync.refresh();
        }
        if (device == 2) {
          expect(LocalStore.readList('study::es::u72')!.first['word'], 'uno');
        }
        sync.dispose();
        academy.dispose();
      }
      expect(writes, 3);
    },
  );
}
