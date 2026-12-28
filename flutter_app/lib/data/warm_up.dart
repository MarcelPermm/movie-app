import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/local_store.dart';
import '../core/session.dart';
import '../core/sync_queue.dart';
import 'actor_repository.dart';
import 'local_first_repository.dart';
import 'book_repository.dart';
import 'budget_repository.dart';
import 'discover_repository.dart';
import 'goal_repository.dart';
import 'movie_repository.dart';
import 'notebook_repository.dart';
import 'profile_repository.dart';
import 'series_repository.dart';
import 'task_repository.dart';
import 'trip_repository.dart';
import 'wishlist_repository.dart';

Future<void> refreshSections(BuildContext context, Set<String> groups) async {
  if (!context.mounted) return;
  final session = context.read<Session>(), api = context.read<ApiClient>();
  final uid = session.userId;
  if (uid == null) return;
  bool current() => context.mounted && session.userId == uid;
  final jobs = <LocalFirstRepository, Future<void> Function()>{};
  void add<T extends LocalFirstRepository>(Future<void> Function(T) action) {
    final repo = context.read<T>();
    jobs[repo] = () => action(repo);
  }

  if (groups.contains('money')) {
    add<BudgetRepository>((r) => r.refresh());
    add<TripRepository>((r) => r.refreshWithExpenses());
  }
  if (groups.contains('tasks')) add<TaskRepository>((r) => r.refresh());
  if (groups.contains('goals')) {
    add<GoalRepository>((r) => r.refresh());
    add<WeekGoalRepository>((r) => r.refresh());
  }
  if (groups.contains('notes')) add<NotebookRepository>((r) => r.refresh());
  if (groups.contains('books')) add<BookRepository>((r) => r.refresh());
  if (groups.contains('wishlist')) add<WishlistRepository>((r) => r.refresh());
  if (groups.contains('cinema')) {
    add<MovieRepository>((r) => r.refresh());
    add<SeriesRepository>((r) => r.refresh());
    add<ActorRepository>((r) => r.refresh(favoritesOnly: true));
    add<ProfileRepository>((r) => r.refresh());
  }
  await SyncQueue.flush(api);
  if (!current()) return;
  if (SyncQueue.pendingFor(uid) > 0) {
    throw ApiException('Есть неотправленные записи');
  }
  await LocalStore.invalidate(uid, groups);
  const labels = {
    'cinema': 'Кино',
    'tasks': 'Задачи',
    'money': 'Деньги',
    'notes': 'Тетрадь',
    'books': 'Книги',
    'goals': 'Цели',
    'wishlist': 'Желания',
  };
  String group(LocalFirstRepository repo) => switch (repo) {
    BudgetRepository() || TripRepository() => 'money',
    TaskRepository() => 'tasks',
    GoalRepository() || WeekGoalRepository() => 'goals',
    NotebookRepository() => 'notes',
    BookRepository() => 'books',
    WishlistRepository() => 'wishlist',
    _ => 'cinema',
  };
  final failed = <String>{};
  for (int i = 0; i < jobs.length && current(); i += 2) {
    await Future.wait(
      jobs.entries.skip(i).take(2).map((entry) async {
        final repo = entry.key;
        for (int n = 0; n < 30 && repo.syncing && current(); n++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (!current()) return;
        if (repo.syncing) {
          failed.add(group(repo));
          return;
        }
        try {
          await entry.value();
          if (repo.lastError != null) failed.add(group(repo));
        } on Object {
          failed.add(group(repo));
        }
      }),
    );
  }
  if (!current()) return;
  session.syncProblems.value = {
    ...session.syncProblems.value.difference(groups.map((k) => labels[k] ?? k).toSet()),
    ...failed.map((k) => labels[k] ?? k),
  };
  if (failed.isNotEmpty) throw ApiException('Не все разделы обновлены');
}

/// Освежить разделы при запуске и при возврате в приложение.
///
/// В два захода: сперва то, что видно на «Сегодня», потом остальное.
/// Сервер на бесплатном тарифе слабый, и десяток запросов разом делят его
/// поровну — а первым нужен главный экран, а не вишлист.
///
/// Каждый раздел сам решает, идти ли в сеть: свежий кэш запроса не даст.
Future<void> warmUp(BuildContext context) async {
  // Всё читаем до первого await: дальше контекст может уже не жить.
  final today = <Future<void> Function()>[
    context.read<TaskRepository>().load,
    context.read<WeekGoalRepository>().load,
    context.read<BudgetRepository>().load,
    context.read<TripRepository>().load,
    context.read<MovieRepository>().load,
    context.read<SeriesRepository>().load,
    context.read<DiscoverRepository>().load,
  ];
  final rest = <Future<void> Function()>[
    context.read<GoalRepository>().load,
    context.read<NotebookRepository>().load,
    context.read<BookRepository>().load,
    context.read<WishlistRepository>().load,
    context.read<ProfileRepository>().load,
  ];

  Future<void> safe(Future<void> Function() load) => load().catchError((Object _) {});

  // Второй заход не ждёт дольше пары секунд: если сервер просыпается,
  // всё равно встанем в одну очередь.
  await Future.any([Future.wait(today.map(safe)), Future<void>.delayed(const Duration(seconds: 2))]);
  for (final load in rest) {
    unawaited(safe(load));
  }
}
