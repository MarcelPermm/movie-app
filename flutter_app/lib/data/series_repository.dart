import '../core/api_client.dart';
import '../models/json.dart';
import '../models/series.dart';
import 'local_first_repository.dart';

/// Сериалы: где остановился, какие серии отмечены, что выходит.
///
/// «Продолжить просмотр» и новые серии показываются на «Сегодня», отметки
/// серий — в карточке сериала. Всё по общим правилам local-first: экран
/// читает кэш сразу, отметка ставится мгновенно, запрос уходит следом.
class SeriesRepository extends LocalFirstRepository {
  SeriesRepository({required super.api, required super.session});

  List<TvProgress> _progress = [];
  List<UpcomingEpisode> _upcoming = [];

  /// Избранные сериалы: о их новых сериях напоминает «Сегодня».
  Set<int> _follows = {};

  bool isFollowed(int showId) => _follows.contains(showId);

  /// Отмеченные серии по сериалам: showId → {(сезон, серия)}.
  final Map<int, Set<(int, int)>> _seen = {};

  List<TvProgress> get progress => List.unmodifiable(_progress);
  List<UpcomingEpisode> get upcoming => List.unmodifiable(_upcoming);

  String get _progressKey => cacheKey('tv_progress');
  String get _upcomingKey => cacheKey('tv_upcoming');
  String get _followsKey => cacheKey('tv_follows');
  String _seenKey(int showId) => cacheKey('tv_seen::$showId');

  TvProgress? progressOf(int showId) {
    for (final p in _progress) {
      if (p.showId == showId) return p;
    }
    return null;
  }

  Future<void> load({bool forceRefresh = false}) async {
    _seen.clear(); // после смены пользователя — его собственные отметки
    _readCache();
    notifyListeners();
    if (forceRefresh || isStale(_progressKey) || isStale(_upcomingKey) || isStale(_followsKey)) {
      await refresh();
    }
  }

  void _readCache() {
    _progress = readCache(_progressKey).map(TvProgress.fromJson).toList();
    _upcoming = readCache(_upcomingKey).map(UpcomingEpisode.tryParse).whereType<UpcomingEpisode>().toList();
    _follows = readCache(_followsKey).map((j) => asInt(j['show_id'])).toSet();
  }

  int _progressRevision = 0, _followsRevision = 0, _upcomingRevision = 0;

  Future<void> refresh() => runSync(() async {
        // Запросы независимы. Быстрые ответы видны сразу, даже если TMDB недоступен.
        final user = session.userId;
        final progress = _progressRevision, follows = _followsRevision, upcoming = _upcomingRevision;
        Future<void> fetch(String path, String key, bool Function() current,
            void Function(List<Map<String, dynamic>>) publish) async {
          final data = await api.get(path);
          if (user != session.userId || !current()) return;
          final rows = (data as List? ?? const []).whereType<Map<String, dynamic>>().toList();
          await writeCache(key, rows, fromServer: true);
          if (user != session.userId || !current()) return;
          publish(rows);
          notifyListeners();
        }

        await Future.wait([
          fetch('/tv/progress', _progressKey, () => progress == _progressRevision,
              (rows) => _progress = rows.map(TvProgress.fromJson).toList()),
          fetch('/tv/follows', _followsKey, () => follows == _followsRevision,
              (rows) => _follows = rows.map((j) => asInt(j['show_id'])).toSet()),
          fetch('/tv/upcoming', _upcomingKey, () => upcoming == _upcomingRevision,
              (rows) => _upcoming = rows.map(UpcomingEpisode.tryParse).whereType<UpcomingEpisode>().toList()),
        ]);
      });

  Future<void> _saveProgress() => writeCache(_progressKey, _progress.map((p) => p.toJson()).toList());

  // Смена источника и серии может произойти быстрее ответа сервера.
  // Для одного сериала отправляем изменения по порядку, не задерживая UI.
  final _writes = <String, Future<void>>{};

  Future<void> _storeProgress(int showId, {void Function()? rollback}) {
    _progressRevision++;
    final user = session.userId;
    final key = cacheKey('progress::$showId');
    final latest = progressOf(showId);
    final saved = _saveProgress();
    final pending = _writes[key] ?? Future<void>.value();
    late final Future<void> write;
    write = pending.then((_) async {
      await saved;
      if (user != session.userId || _writes[key] != write) return;
      final path = '/tv/progress/$showId';
      if (latest == null) {
        await push(() => api.delete(path), rollback: () {
          if (user == session.userId && _writes[key] == write) rollback?.call();
        });
      } else {
        await push(() => api.put(path, body: {
          'title': latest.title,
          'poster_path': ?latest.posterPath,
          'backdrop_path': ?latest.backdropPath,
          'season': latest.season,
          'episode': latest.episode,
          'source': ?latest.source,
        }));
      }
    }).whenComplete(() {
      if (_writes[key] == write) _writes.remove(key);
    });
    return _writes[key] = write;
  }

  /// Плеер открыт на серии — запоминаем, чтобы продолжить с неё.
  Future<void> recordOpen({
    required int showId,
    required String title,
    String? posterPath,
    String? backdropPath,
    required int season,
    required int episode,
    String? source,
  }) async {
    final old = progressOf(showId);
    final next = TvProgress(
      showId: showId,
      title: title,
      posterPath: posterPath ?? old?.posterPath,
      backdropPath: backdropPath ?? old?.backdropPath,
      season: season,
      episode: episode,
      source: source ?? old?.source,
      updatedAt: DateTime.now(),
    );
    _progress = [next, ..._progress.where((p) => p.showId != showId)];
    notifyListeners();
    await _storeProgress(showId);
  }

  /// Сдвинуть «Продолжить» на следующую серию — после того как текущую
  /// отметили просмотренной. Без запроса в плеер: человек мог отметить
  /// серию, просто листая список.
  Future<void> advance(int showId, {required int season, required int episode}) async {
    final old = progressOf(showId);
    if (old == null) return;
    final next = old.copyWith(season: season, episode: episode);
    _progress = _progress.map((p) => p.showId == showId ? next : p).toList();
    notifyListeners();
    await _storeProgress(showId);
  }

  /// Убрать сериал из «Продолжить просмотр».
  Future<void> dismiss(int showId) async {
    final backup = progressOf(showId);
    _progress = _progress.where((p) => p.showId != showId).toList();
    notifyListeners();
    await _storeProgress(showId, rollback: () {
      if (backup != null) {
        _progress = [backup, ..._progress.where((p) => p.showId != showId)];
        _saveProgress();
      }
    });
  }

  // ─── Избранное ──────────────────────────────────────────────────────

  /// Добавить сериал в избранное или убрать оттуда.
  ///
  /// После добавления сразу освежаем ленту новых серий: человек ждёт, что
  /// ближайшая серия появится на «Сегодня», а не через полчаса.
  Future<void> toggleFollow({required int showId, required String title, String? posterPath}) async {
    _followsRevision++;
    final revision = ++_upcomingRevision;
    final user = session.userId;
    final follow = !isFollowed(showId);
    final backup = {..._follows};
    follow ? _follows.add(showId) : _follows.remove(showId);
    if (!follow) {
      _upcoming = _upcoming
          .map((u) => u.showId == showId ? u.withFavorite(false) : u)
          .toList();
    }
    notifyListeners();
    await writeCache(_followsKey, _follows.map((id) => {'show_id': id}).toList());

    final ok = await push(
      () => follow
          ? api.put('/tv/follows/$showId', body: {'title': title, 'poster_path': ?posterPath})
          : api.delete('/tv/follows/$showId'),
      rollback: () => _follows = backup,
    );
    if (ok == null && lastError != null) return;
    try {
      final upcoming = await api.get('/tv/upcoming');
      if (revision != _upcomingRevision || user != session.userId) return;
      await writeCache(_upcomingKey, (upcoming as List?) ?? const [], fromServer: true);
      if (revision != _upcomingRevision || user != session.userId) return;
      _upcoming = readCache(_upcomingKey).map(UpcomingEpisode.tryParse).whereType<UpcomingEpisode>().toList();
      notifyListeners();
    } on ApiException {
      // Обновится при следующей синхронизации.
    }
  }

  // ─── Отметки серий ──────────────────────────────────────────────────

  Set<(int, int)> seenOf(int showId) {
    return _seen.putIfAbsent(showId, () {
      return readCache(_seenKey(showId))
          .map((j) => (asInt(j['season']), asInt(j['episode'])))
          .toSet();
    });
  }

  bool isSeen(int showId, int season, int episode) => seenOf(showId).contains((season, episode));

  int seenInSeason(int showId, int season) => seenOf(showId).where((e) => e.$1 == season).length;

  /// Освежить отметки сериала с сервера. Не через runSync: карточку
  /// открывают, пока идёт общее обновление, и ждать его она не должна.
  Future<void> loadSeen(int showId) async {
    seenOf(showId);
    notifyListeners();
    try {
      final data = await api.get('/tv/$showId/watched-episodes');
      await writeCache(_seenKey(showId), (data as List?) ?? const [], fromServer: true);
      _seen.remove(showId);
      seenOf(showId);
      notifyListeners();
    } on ApiException {
      // Остаются отметки из кэша.
    }
  }

  Future<void> _saveSeen(int showId) => writeCache(
        _seenKey(showId),
        seenOf(showId).map((e) => {'season': e.$1, 'episode': e.$2}).toList(),
      );

  /// Отметить или снять серии одного сезона (одну или весь сезон разом).
  Future<void> setWatched(int showId, int season, List<int> episodes, bool watched) async {
    if (episodes.isEmpty) return;
    _upcomingRevision++;
    final seen = seenOf(showId);
    final backup = {...seen};
    for (final e in episodes) {
      watched ? seen.add((season, e)) : seen.remove((season, e));
    }
    if (watched) {
      // Отмеченная свежая серия больше не «новая».
      _upcoming = _upcoming
          .where((u) => !(u.showId == showId && u.season == season && episodes.contains(u.episode)))
          .toList();
      await writeCache(_upcomingKey, _upcoming.map(_upcomingJson).toList());
    }
    notifyListeners();
    await _saveSeen(showId);

    await push(
      () => api.post('/tv/$showId/watched-episodes', body: {
        'season': season,
        'episodes': episodes,
        'watched': watched,
      }),
      rollback: () {
        _seen[showId] = backup;
        _saveSeen(showId);
      },
    );
  }

  static Map<String, dynamic> _upcomingJson(UpcomingEpisode u) => {
        'show_id': u.showId,
        'title': u.title,
        'poster_path': u.posterPath,
        'backdrop_path': u.backdropPath,
        'season': u.season,
        'episode': u.episode,
        'name': u.name,
        'air_date': u.airDate.toIso8601String().substring(0, 10),
        'watching': u.watching,
        'favorite': u.favorite,
      };
}
