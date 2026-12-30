import 'package:flutter/material.dart';
import '../diary/diary_screen.dart';
import '../academy/progress.dart';
import '../widgets/trip_cover.dart';
import 'trips_screen.dart';
import 'budget_screen.dart';
import 'goals_screen.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../core/organizer.dart';
import '../games/games_screen.dart';
import 'statement_review.dart';
import 'continue_watching.dart';
import 'trip_tools.dart';
import '../academy/academy_screen.dart';
import '../data/budget_repository.dart';
import '../data/discover_repository.dart';
import '../data/goal_repository.dart';
import '../data/movie_repository.dart';
import '../data/task_repository.dart';
import '../data/trip_repository.dart';
import '../models/json.dart';
import '../models/movie.dart';
import '../models/task.dart';
import '../models/trip.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/trip_postcard.dart';
import '../widgets/poster_card.dart';
import '../widgets/series_today.dart';
import '../data/series_repository.dart';
import '../widgets/task_bits.dart';
import 'hub_screens.dart';
import 'movie_detail_screen.dart';
import 'tasks_screen.dart';
import 'tonight_screen.dart';
import 'trip_detail_screen.dart';
import 'wrapped_screen.dart';
import '../widgets/net_image.dart';

part 'day_studio.dart';
part 'day_evening.dart';

/// Главный экран: всё, что важно сегодня, — по одной карточке на раздел.
class TodayScreen extends StatelessWidget {
  final VoidCallback? onOpenMoney;
  final VoidCallback? onSearch;
  final Widget? profile, sync;
  const TodayScreen({
    super.key,
    this.onOpenMoney,
    this.onSearch,
    this.profile,
    this.sync,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Organizer.watch,
    builder: (context, _) => _refreshable(
      context,
      _DayStudio(data: _TodayData.of(context), shell: this),
    ),
  );
}

String budgetCaption(int planned, int spentCents, String month) => planned <= 0
    ? 'Потрачено за $month'
    : spentCents > planned * 100
    ? 'Перерасход за $month'
    : 'Осталось на $month';
String _money(int n) => Organizer.private ? '•••• ₽' : formatMoney(n);
String _cents(int n) => Organizer.private ? '•••• ₽' : formatCents(n);

Widget _refreshable(BuildContext context, Widget child) => RefreshIndicator(
  color: AppColors.gold,
  backgroundColor: AppColors.sheet,
  onRefresh: () => Future.wait([
    context.read<TaskRepository>().refresh(),
    context.read<WeekGoalRepository>().refresh(),
    context.read<BudgetRepository>().refresh(),
    context.read<TripRepository>().refresh(),
    context.read<MovieRepository>().refresh(),
    context.read<SeriesRepository>().refresh(),
  ]),
  child: child,
);

const _weekdays = [
  'понедельник',
  'вторник',
  'среда',
  'четверг',
  'пятница',
  'суббота',
  'воскресенье',
];
const _monthsGen = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

bool _isToday(DateTime d) {
  final now = DateTime.now();
  return d.year == now.year && d.month == now.month && d.day == now.day;
}

/// Заголовок карточки: значок, название и необязательная ссылка справа.
class _CardTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const _CardTitle({
    required this.icon,
    required this.title,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.gold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: Text(action!),
          ),
      ],
    );
  }
}

/// Главная кнопка экрана — подборка на вечер.
class _TonightCard extends StatelessWidget {
  const _TonightCard();

  @override
  Widget build(BuildContext context) {
    final evening = DateTime.now().hour >= 17;
    final tones = featureColors(FeatureTone.tonight);
    final fg = featureForeground(tones);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const TonightScreen())),
      child: Ink(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tones,
          ),
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: AppTheme.spec.isDark
              ? Border.all(color: AppColors.goldWash(0.35))
              : null,
        ),
        child: Row(
          children: [
            Icon(Icons.local_movies_outlined, size: 32, color: fg),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    evening
                        ? 'Что посмотреть сегодня?'
                        : 'Что посмотреть вечером?',
                    style: AppText.display(17, color: fg, height: 1.2),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Настроение, время и компания — и подборка готова',
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.7),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: fg),
          ],
        ),
      ),
    );
  }
}

/// Поездка, которая идёт сейчас, или ближайшая предстоящая.
abstract final class _TripCard {
  static (Trip, int?, int?)? _pick(TripRepository repo) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    Trip? current;
    int? dayOf;
    int? totalDays;
    for (final t in repo.rootTrips) {
      final a = parseDate(t.startDate);
      final b = parseDate(t.endDate) ?? a;
      if (a == null || b == null) continue;
      final lo = a.isBefore(b) ? a : b;
      final hi = a.isBefore(b) ? b : a;
      if (!today.isBefore(lo) && !today.isAfter(hi)) {
        current = t;
        dayOf = today.difference(lo).inDays + 1;
        totalDays = hi.difference(lo).inDays + 1;
        break;
      }
    }
    if (current != null) return (current, dayOf, totalDays);
    final upcoming = repo.upcoming;
    return upcoming.isEmpty ? null : (upcoming.first, null, null);
  }
}

class _WatchlistRail extends StatelessWidget {
  const _WatchlistRail();

  @override
  Widget build(BuildContext context) {
    final movies = context.watch<MovieRepository>().watchlist.take(12).toList();
    if (movies.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(2, 4, 0, 10),
            child: Text('В СПИСКЕ К ПРОСМОТРУ', style: kEyebrowStyle),
          ),
          SizedBox(
            height: 210,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: movies.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => SizedBox(
                width: 112,
                child: PosterCard(
                  title: movies[i].title,
                  subtitle: movies[i].shortMeta,
                  imageUrl: movies[i].posterUrl,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MovieDetailScreen(movie: movies[i]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalsCard extends StatelessWidget {
  const _GoalsCard();

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<GoalRepository>();
    final total = repo.goals.length;
    if (total == 0) return const SizedBox.shrink();
    final done = repo.doneCount;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(
            icon: Icons.flag_outlined,
            title: repo.period == 'year'
                ? 'Цели года · $done из $total'
                : 'Цели месяца · $done из $total',
            action: 'Все',
            onAction: () =>
                Navigator.push(context, sectionRoute(const GoalsScreen())),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: done / total,
              minHeight: 6,
              backgroundColor: AppColors.surfaceHigh,
              valueColor: AlwaysStoppedAnimation(AppColors.green),
            ),
          ),
        ],
      ),
    );
  }
}

class _WrappedCard extends StatelessWidget {
  const _WrappedCard();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    // В январе интереснее прошлый год — он уже закончился.
    final year = now.month == 1 ? now.year - 1 : now.year;
    final tones = featureColors(FeatureTone.wrapped);
    final fg = featureForeground(tones);

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => WrappedScreen(year: year))),
      child: Ink(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tones,
          ),
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: AppTheme.spec.isDark
              ? Border.all(color: AppColors.border)
              : null,
        ),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_outlined, size: 28, color: fg),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Итоги $year',
                    style: AppText.display(17, color: fg, height: 1.2),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Фильмы, книги, поездки и деньги за год',
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.7),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: fg),
          ],
        ),
      ),
    );
  }
}

// ─── Широкий экран: раскладки тем ─────────────────────────────────────

String _hello(DateTime now) => now.hour < 5
    ? 'Доброй ночи'
    : now.hour < 12
    ? 'Доброе утро'
    : now.hour < 18
    ? 'Добрый день'
    : 'Добрый вечер';

String _daysWord(int n) {
  final mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 14) return 'дней';
  switch (n % 10) {
    case 1:
      return 'день';
    case 2:
    case 3:
    case 4:
      return 'дня';
    default:
      return 'дней';
  }
}

/// Всё, что нужно главному экрану, — собрано из репозиториев один раз.
class _TodayData {
  final DateTime now;
  final String? name;
  final Movie? pick;
  final bool pickFromList;
  final List<Movie> watchlist;
  final BudgetRepository budget;
  final TaskRepository tasks;
  final TripRepository trips;
  final GoalRepository goals;
  final (Trip, int?, int?)? trip;

  const _TodayData({
    required this.now,
    required this.name,
    required this.pick,
    required this.pickFromList,
    required this.watchlist,
    required this.budget,
    required this.tasks,
    required this.trips,
    required this.goals,
    required this.trip,
  });

  factory _TodayData.of(BuildContext context) {
    final movies = context.watch<MovieRepository>();
    final discover = context.watch<DiscoverRepository>();
    final trips = context.watch<TripRepository>();
    final watchlist = movies.watchlist;

    // Фильм вечера: первый из списка «к просмотру», у которого есть кадр;
    // если список пуст — что-то из популярного.
    Movie? pick;
    var fromList = false;
    for (final m in watchlist) {
      if (m.backdropPath != null && m.backdropPath!.isNotEmpty) {
        pick = m;
        fromList = true;
        break;
      }
    }
    if (pick == null && discover.heroSlides.isNotEmpty) {
      pick = discover.heroSlides.first;
    }

    return _TodayData(
      now: DateTime.now(),
      name: context.watch<Session>().displayName,
      pick: pick,
      pickFromList: fromList,
      watchlist: watchlist,
      budget: context.watch<BudgetRepository>(),
      tasks: context.watch<TaskRepository>(),
      trips: trips,
      goals: context.watch<GoalRepository>(),
      trip: _TripCard._pick(trips),
    );
  }

  String get greeting =>
      name == null || name!.isEmpty ? _hello(now) : '${_hello(now)}, $name';
  String get dateLine =>
      '${_weekdays[now.weekday - 1]}, ${now.day} ${_monthsGen[now.month - 1]}';

  int get planned => budget.plannedTotal;
  int get spentCents => budget.totalCents;
  int get left => planned * 100 - spentCents;
  bool get overspent => planned > 0 && left < 0;
  String get monthName => monthNames[budget.month.month - 1].toLowerCase();

  bool get tasksToday => _isToday(tasks.day);
  int get tasksAll => tasks.tasks.where((t) => !t.isCancelled).length;
  int get tasksDone => tasks.done.length;

  String? get tripStatus {
    final t = trip;
    if (t == null) return null;
    final (item, dayOf, total) = t;
    if (dayOf != null) return 'идёт сейчас · день $dayOf из $total';
    final d = item.daysUntil ?? 0;
    return 'через $d ${_daysWord(d)}';
  }

  String get pickReason {
    final m = pick;
    if (m == null) return '';
    if (m.aiReason != null && m.aiReason!.isNotEmpty) return m.aiReason!;
    return pickFromList
        ? 'Давно лежит в вашем списке к просмотру'
        : 'Сейчас смотрят чаще всего';
  }

  String get pickMeta {
    final m = pick;
    if (m == null) return '';
    return [
      'На вечер',
      if (m.releaseYear != null) '${m.releaseYear}',
      if (m.genres.isNotEmpty) m.genres.first.toLowerCase(),
    ].join(' · ');
  }

  void openPick(BuildContext context) {
    final m = pick;
    if (m == null) return;
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: m)));
  }

  void openTonight(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const TonightScreen()));

  void openTrip(BuildContext context) {
    final t = trip;
    if (t == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: t.$1.id)),
    );
  }

  void openWrapped(BuildContext context) {
    final year = now.month == 1 ? now.year - 1 : now.year;
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => WrappedScreen(year: year)));
  }

  void openTasks(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(appBar: AppBar(), body: const TasksScreen()),
    ),
  );
}

/// Вернуть «Задачи» и цели недели к сегодняшнему дню.
void _backToToday(BuildContext context) {
  final now = DateTime.now();
  context.read<TaskRepository>().setDay(now);
  context.read<WeekGoalRepository>().showPeriodOf(now);
}

/// Цели недели под задачами дня: прогресс и то, что ещё не сделано.
///
/// Показываем только текущую неделю — если в «Задачах» листали вперёд,
/// здесь не должно появиться чужое.
class _WeekGoalsMini extends StatelessWidget {
  final VoidCallback onOpen;
  static const int limit = 3;

  /// Отбить от задач тонкой линией (в карточке телефона).
  final bool divided;

  const _WeekGoalsMini({required this.onOpen, this.divided = false});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<WeekGoalRepository>();
    if (repo.periodKey != ymd(weekStart(DateTime.now()))) {
      return const SizedBox.shrink();
    }

    final goals = repo.goals;
    final done = repo.doneCount;
    final open = goals.where((g) => !g.done).toList();
    final paper = AppTheme.spec.id == AppThemeId.paper;

    final header = Row(
      children: [
        Expanded(
          child: Text(
            paper ? 'ЦЕЛИ НЕДЕЛИ' : 'Цели недели',
            style: paper
                ? kEyebrowStyle
                : TextStyle(
                    color: AppColors.textDim,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
          ),
        ),
        if (goals.isNotEmpty)
          Text(
            '$done из ${goals.length}',
            style: TextStyle(
              color: AppColors.textDim,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(top: paper ? 22 : 14),
      child: Container(
        padding: divided ? const EdgeInsets.only(top: 12) : EdgeInsets.zero,
        decoration: divided
            ? BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header,
            if (goals.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  onPressed: onOpen,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Поставить цели на неделю'),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              ThinProgress(value: done / goals.length),
              const SizedBox(height: 4),
              if (open.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Все цели недели выполнены 🎉',
                    style: TextStyle(color: AppColors.textDim, fontSize: 13),
                  ),
                ),
              for (final g in open.take(limit))
                InkWell(
                  onTap: () => repo.toggle(g),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        TaskCheck(done: false, size: 16),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            g.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (g.isWork) ...[
                          const SizedBox(width: 8),
                          const WorkPill(dense: true),
                        ],
                      ],
                    ),
                  ),
                ),
              if (open.length > limit)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'и ещё ${open.length - limit}',
                    style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
