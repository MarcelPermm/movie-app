import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/academy/atlas/atlas_state.dart';
import 'package:movie_app/core/account_sync.dart';
import 'package:movie_app/core/life_store.dart';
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
    'Independent installs exchange entries, study sessions, books, goals and deletions',
    () async {
      var revision = 0, conflict = true;
      Map<String, dynamic>? cloud;
      final id = LifeStore.newId();
      String? word;
      const user = 88;
      const empty = {
        'user': user,
        'version': 1,
        'expenses': [],
        'travel': [],
        'trips': [],
        'review': [],
        'plans': {},
      };
      http.Response ok(Object data) =>
          http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
      for (final device in ['pc', 'web', 'android', 'pc-restored']) {
        await LocalStore.clear();
        final session = Session(
          ledger: LocalLedger(read: (_) => null, write: (_, _) {}),
        );
        await session.signIn({
          'id': user,
          'username': 'demo',
          'budget_session': 'fixture',
        });
        final sync = AccountSync(
          session,
          httpClient: MockClient((req) async {
            expect(req.headers['Authorization'], 'Bearer fixture');
            if (req.method == 'GET') {
              final q = req.url.queryParameters;
              expect(q['extended'], 'true');
              return ok({
                'user': user,
                'revision': 1,
                'document': q['known_budget'] == '1' ? null : empty,
                'changes': {},
                'progress_revision': revision,
                'progress': q['known_progress'] == '$revision' ? null : cloud,
              });
            }
            expect(req.url.path, '/budget/cloud/progress');
            final d = jsonDecode(utf8.decode(req.bodyBytes));
            expect(d['user'], user);
            expect(d['revision'], revision);
            expect(d['extended'], true);
            expect(jsonEncode(d), isNot(contains('local-only')));
            if (conflict) {
              conflict = false;
              cloud = {
                'organizer': {
                  'pins': ['Дневник', 'Языки'],
                },
              };
              revision++;
              return http.Response('', 409);
            }
            cloud = d['document'];
            return ok({'user': user, 'revision': ++revision});
          }),
        );
        final state = AtlasState('en', 1);
        await LocalStore.writeMap('diaryHidden::u88', {'hidden': 'local-only'});
        await LocalStore.writeMap('downloads::u88', {'file': 'local-only'});
        if (device == 'pc') {
          await LifeStore.saveEntry(user, id, {
            'txt': 'Первая запись',
            'levels': {'0': 8, '2': 5},
          });
          word = state.saveWord('blue moon', 'редкое явление');
          state.mark(word, true);
          state.saveBook(1, 2);
        }
        await sync.refresh();
        expect(session.budgetStatus.value, startsWith('Обновлено'));
        expect(cloud!['organizer']['pins'], ['Дневник', 'Языки']);
        expect(state.byId(word!)?.meaning, 'редкое явление');
        expect(state.dueDate(word), state.day(1));
        if (device == 'web') {
          expect(LifeStore.diary[id]['levels']['0'], 8);
          expect(state.position(1), 2);
          state.setGoal(12);
          state.saveBook(1, 6, done: true);
          await LifeStore.saveEntry(user, id, {
            'txt': 'Правка',
            'levels': {'0': 9},
          });
          await sync.refresh();
        } else if (device == 'android') {
          expect(LifeStore.diary[id]['txt'], 'Правка');
          expect(state.goal, 12);
          expect(state.done(1), true);
          await LifeStore.saveEntry(user, id, null);
          await sync.refresh();
        } else if (device == 'pc-restored') {
          expect(LifeStore.diary, isEmpty);
          expect(state.done(1), true);
          expect(state.todayCount, 1);
        }
        sync.dispose();
        state.dispose();
      }
      expect(revision, 4);
    },
  );
  test(
    'A stale editor cannot save into another profile; private switch remains local',
    () async {
      LocalStore.bind(7);
      await LifeStore.saveEntry(7, 'note', {'txt': 'A'});
      await LocalStore.writeMap('diaryHidden::u7', {'hidden': true});
      await LocalStore.clearSession();
      LocalStore.bind(9);
      expect(LifeStore.diary, isEmpty);
      await expectLater(
        LifeStore.saveEntry(7, 'note', {'txt': 'B'}),
        throwsStateError,
      );
      expect(LifeStore.diary, isEmpty);
      LocalStore.bind(7);
      expect(LifeStore.diary['note']['txt'], 'A');
      expect(LocalStore.readMap('diaryHidden::u7')?['hidden'], true);
    },
  );
  test(
    'Concurrent journal drafts remain separate and a deletion does not resurrect old data',
    () {
      ProgressMap doc(Map<String, dynamic> m) => {
        'organizer': {'diaryV6': m},
      };
      const a = {'txt': 'old'},
          b = {'txt': 'pc', 'revisionId': 'abc'},
          c = {'txt': 'web', 'revisionId': 'def'};
      final base = doc({'n': a, 'delete': a});
      final local = doc({'n': b});
      final remote = doc({'n': c, 'delete': a, 'new': b});
      final out = mergeProgress(base, local, remote);
      expect(out, doc({'n': c, 'n_abc': b, 'new': b}));
      expect(mergeProgress(out, out, out), out);
    },
  );
  test(
    'A bookmark and an answer on different devices keep the same schedule',
    () {
      ProgressMap doc(bool pin, int rounds, String due) => {
        'organizer': {
          'atlasV6': {
            'en': {
              'records': {
                'x': {'saved': pin, 'rounds': rounds, 'due': due},
              },
            },
          },
        },
      };
      expect(
        mergeProgress(
          doc(false, 1, 'old'),
          doc(true, 1, 'old'),
          doc(false, 2, 'new'),
        ),
        doc(true, 2, 'new'),
      );
    },
  );
}
