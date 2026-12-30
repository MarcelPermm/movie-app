import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../adventures/adventure_hub.dart';
import '../theme.dart';
import 'air_hockey.dart';
import 'battleship_game.dart';
import 'board_games.dart';
import 'daily_game.dart';
import 'game_artwork.dart';
import 'games_common.dart';
import 'hoops_game.dart';
import 'lander_game.dart';
import 'logic_sports.dart' show DartsMode;
import 'orbit_game.dart';
import 'party_games.dart';
import 'puzzle_games.dart';
import 'racing_games.dart';
import 'reaction_game.dart';
import 'ricochet_game.dart';
import 'ricochet_physics.dart' show Circuit;
import 'solo_games.dart';
import 'sports_games.dart';
import 'words_game.dart';

class _Game {
  final Cover art;
  final String title, about;
  final int min, max;
  final Widget Function(int players) start;
  const _Game(this.art, this.title, this.about, this.min, this.max, this.start);
  bool get bot => art == Cover.hockey || art == Cover.connect || art == Cover.crosses;
  bool get setup => art == Cover.spy || art == Cover.identity;
  bool get teams => art == Cover.words;
  bool get quickDuel =>
      const {Cover.reflex, Cover.sprint, Cover.crosses, Cover.goal, Cover.connect}.contains(art);
  String get mode => bot
      ? 'Бот или друг'
      : teams
      ? 'По командам'
      : switch (art) {
          Cover.spy || Cover.identity => 'Компания',
          Cover.cycles || Cover.sprint || Cover.reflex => 'Одновременно',
          Cover.fleet => 'Передача экрана',
          Cover.daily => 'Каждый день',
          Cover.ricochet => '12 трасс',
          Cover.orbit ||
          Cover.goal ||
          Cover.pairs ||
          Cover.squares ||
          Cover.bowling ||
          Cover.darts ||
          Cover.golf ||
          Cover.hoops => 'По очереди',
          Cover.sudoku || Cover.circuit || Cover.mine || Cover.tiles => 'Головоломка',
          _ => 'Аркада',
        };
  String get count => teams
      ? '2–4 команды'
      : min == max
      ? min == 1
            ? 'Один игрок'
            : 'Два игрока'
      : '$min–$max ${max >= 5 ? 'игроков' : 'игрока'}';
  String? get record {
    switch (art) {
      case Cover.reflex:
        final ms = BestScore.get('reflex');
        return ms == 0 ? null : 'Рекорд $ms мс';
      case Cover.ricochet:
        final levels = Circuit.all.length;
        final passed = BestScore.completed('ricochet_', levels);
        return passed == 0 ? null : 'Пройдено $passed из $levels';
      case Cover.tiles:
      case Cover.hoops:
      case Cover.snake:
        final score = BestScore.get(art == Cover.tiles ? '2048' : art.name);
        return score == 0 ? null : 'Рекорд $score';
      default:
        return null;
    }
  }
}

enum _Filter { all, recent, solo, duo, party, liked, quickDuel }

const _recent = {
  Cover.ricochet,
  Cover.orbit,
  Cover.spy,
  Cover.identity,
  Cover.pairs,
  Cover.circuit,
  Cover.daily,
  Cover.hoops,
  Cover.lander,
};

final _catalog = [
  _Game(
    Cover.hockey,
    'Аэрохоккей',
    'Забей семь голов. Управляй битой мышью, клавишами или пальцем.',
    1,
    2,
    (n) => AirHockeyScreen(vsBot: n == 1),
  ),
  _Game(
    Cover.ricochet,
    'Рикошет',
    'Проведи шайбу через порталы и подвижные ворота. Собери звёзды на 12 трассах.',
    1,
    1,
    (_) => const RicochetScreen(),
  ),
  _Game(
    Cover.orbit,
    'Дуэль на орбите',
    'Используй притяжение планет, чтобы провести снаряд к кораблю соперника.',
    2,
    2,
    (_) => const OrbitScreen(),
  ),
  _Game(
    Cover.spy,
    'Шпион',
    'Задавайте друг другу вопросы, вычислите шпиона и сохраните место встречи в тайне.',
    3,
    12,
    (_) => const SpyScreen(),
  ),
  _Game(
    Cover.hoops,
    'Баскетбол',
    'Выбери силу и угол броска. Попади в кольцо с разных точек площадки.',
    1,
    2,
    (n) => HoopsScreen(players: n),
  ),
  _Game(
    Cover.bowling,
    'Боулинг',
    'Выбери угол, добавь подкрутку и сбей все кегли за один бросок.',
    1,
    4,
    (n) => BowlingScreen(players: n),
  ),
  _Game(
    Cover.golf,
    'Мини-гольф',
    'Шесть лунок с бортами и песком. Пройди поле за минимум ударов.',
    1,
    4,
    (n) => MiniGolfScreen(players: n),
  ),
  _Game(
    Cover.daily,
    'Слово дня',
    'Угадай слово из пяти букв за шесть попыток. Тренируйся между ежедневными заданиями.',
    1,
    1,
    (_) => const DailyScreen(),
  ),
  _Game(
    Cover.lander,
    'Лунная посадка',
    'Следи за скоростью и топливом. Мягко посади модуль на платформу.',
    1,
    1,
    (_) => const LanderScreen(),
  ),
  _Game(
    Cover.cycles,
    'Световые мотоциклы',
    'Оставляй за собой световой след и отрезай соперникам путь.',
    2,
    4,
    (n) => LightCyclesScreen(players: n),
  ),
  _Game(
    Cover.darts,
    'Дартс',
    'Выбирай между классическим 301 и пятью раундами на очки.',
    1,
    4,
    (n) => DartsScreen(players: n, mode: DartsMode.x301),
  ),
  _Game(
    Cover.circuit,
    'Контакт',
    'Поворачивай провода и зажги все узлы. Четыре размера поля и подсказки.',
    1,
    1,
    (_) => const CircuitScreen(),
  ),
  _Game(
    Cover.pairs,
    'Найди пару',
    'Запоминай карточки и находи одинаковые. Собранная пара даёт ещё один ход.',
    1,
    2,
    (n) => PairsScreen(players: n),
  ),
  _Game(
    Cover.identity,
    'Кто я?',
    'Задавай вопросы и угадывай, кто на твоей карточке. Можно добавить свои слова.',
    2,
    12,
    (n) => WhoAmIScreen(initialPlayers: n),
  ),
  _Game(
    Cover.fleet,
    'Морской бой',
    'Расставь свой флот и найди все корабли противника.',
    2,
    2,
    (_) => const BattleshipScreen(),
  ),
  _Game(
    Cover.goal,
    'Пенальти',
    'Попробуй перехитрить вратаря в серии из пяти ударов.',
    2,
    2,
    (_) => const PenaltyScreen(),
  ),
  _Game(
    Cover.sprint,
    'Тап-гонка',
    'Разгоняй машину нажатиями. Кто быстрее доберётся до финиша?',
    2,
    4,
    (n) => TapRaceScreen(players: n),
  ),
  _Game(
    Cover.snake,
    'Змейка',
    'Собирай яблоки, уклоняйся от хвоста и побей свой рекорд.',
    1,
    1,
    (_) => const SnakeScreen(),
  ),
  _Game(
    Cover.reflex,
    'Реакция',
    'Жди зелёного и нажми первым. Фальстарт стоит одного очка.',
    2,
    4,
    (n) => ReactionScreen(players: n),
  ),
  _Game(
    Cover.words,
    'Объясни слово',
    'Объясняй слова своей команде, пока не закончилось время.',
    2,
    4,
    (n) => WordsScreen(teams: n),
  ),
  _Game(
    Cover.connect,
    'Четыре в ряд',
    'Собери линию из четырёх фишек раньше соперника.',
    1,
    2,
    (n) => ConnectFourScreen(vsBot: n == 1),
  ),
  _Game(
    Cover.squares,
    'Точки и квадраты',
    'Замкни квадрат и получи ещё один ход.',
    2,
    4,
    (n) => DotsAndBoxesScreen(players: n),
  ),
  _Game(
    Cover.crosses,
    'Крестики-нолики',
    'Три в ряд по вертикали, горизонтали или диагонали.',
    1,
    2,
    (n) => TicTacToeScreen(vsBot: n == 1),
  ),
  _Game(
    Cover.tiles,
    '2048',
    'Объединяй одинаковые плитки и доберись до 2048.',
    1,
    1,
    (_) => const Game2048Screen(),
  ),
  _Game(
    Cover.mine,
    'Сапёр',
    'Найди безопасные клетки на одном из трёх полей.',
    1,
    1,
    (_) => const MinesweeperScreen(),
  ),
  _Game(
    Cover.sudoku,
    'Судоку',
    'Заполни сетку цифрами без повторов. Три уровня сложности.',
    1,
    1,
    (_) => const SudokuScreen(),
  ),
];

/// Offline library. Exactly one scrollable so mouse, touch and page keys
/// all act on the same surface.
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});
  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  static const _key = 'games::stars';
  final _random = math.Random();
  final _stars = <String>{};
  final _played = <String, int>{};
  List<_Game> get _last {
    final games = _catalog.where((g) => _played.containsKey(g.art.name) && g.art != Cover.daily).toList();
    games.sort((a, b) => _played[b.art.name]!.compareTo(_played[a.art.name]!));
    return games.take(3).toList();
  }

  final _scroll = ScrollController();

  @override
  void dispose() {
    LocalStore.progressInstalled.removeListener(_installed);
    _scroll.dispose();
    super.dispose();
  }

  void _select(_Filter filter) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _filter = filter);
  }

  int _featured = 0;
  _Filter _filter = _Filter.all;
  static const _features = [
    Cover.hockey,
    Cover.ricochet,
    Cover.orbit,
    Cover.spy,
    Cover.golf,
    Cover.cycles,
    Cover.bowling,
  ];
  _Game get _spotlight => _catalog.firstWhere((g) => g.art == _features[_featured]);
  List<_Game> get _games => _catalog
      .where(
        (g) => switch (_filter) {
          _Filter.all => true,
          _Filter.recent => _recent.contains(g.art),
          _Filter.solo => g.min == 1,
          _Filter.duo => g.min <= 2 && g.max >= 2 && !g.teams,
          _Filter.party => g.max >= 3,
          _Filter.liked => _stars.contains(g.art.name),
          _Filter.quickDuel => g.quickDuel,
        },
      )
      .toList();

  @override
  void initState() {
    super.initState();
    LocalStore.progressInstalled.addListener(_installed);
    _loadStars();
  }

  void _installed() {
    if (mounted) setState(_loadStars);
  }

  void _loadStars() {
    try {
      final uid = LocalStore.activeOwner;
      final history = uid == null ? null : LocalStore.readMap('practice::u$uid')?['played'];
      _played.clear();
      if (history is Map) {
        for (final g in _catalog) {
          final value = history[g.art.name];
          if (value is int) _played[g.art.name] = value;
        }
      }
      final names = LocalStore.readMap(_key)?['titles'];
      _stars.clear();
      if (names is List) _stars.addAll(names.whereType<String>());
    } on StateError {
      // The catalog is also usable without local storage.
    }
  }

  Future<void> _toggle(_Game g) async {
    setState(() {
      if (!_stars.remove(g.art.name)) _stars.add(g.art.name);
    });
    try {
      await LocalStore.writeMap(_key, {'titles': _stars.toList()});
    } on Object {
      // Changes remain available during this session.
    }
  }

  bool _liked(_Game g) => _stars.contains(g.art.name);
  void _rotate(int n) => setState(() => _featured = (_featured + n) % _features.length);

  Future<void> _open(_Game game, {int? players}) async {
    int? n = players;
    if (n == null) {
      if (game.setup) {
        n = _filter == _Filter.duo ? 2 : 4;
      } else if (game.min == game.max) {
        n = game.min;
      } else if (_filter == _Filter.solo) {
        n = 1;
      } else if (_filter == _Filter.duo || _filter == _Filter.quickDuel) {
        n = 2;
      } else {
        n = await pickPlayers(
          context,
          title: game.title,
          min: _filter == _Filter.party && !game.teams ? 3 : game.min,
          max: game.max,
          unit: game.teams ? 'команды' : 'игрока',
          againstBot: game.bot,
          description: game.about,
        );
      }
    }
    if (n == null || !mounted) return;
    var screen = game.start(n);
    if (game.art == Cover.darts) {
      final mode = await pickDartsMode(context);
      if (mode == null || !mounted) return;
      screen = DartsScreen(players: n, mode: mode);
    }
    if (!mounted) return;
    final uid = LocalStore.activeOwner;
    _played[game.art.name] = DateTime.now().millisecondsSinceEpoch;
    if (uid != null) {
      final key = 'practice::u$uid';
      final data = LocalStore.readMap(key) ?? <String, dynamic>{};
      data['played'] = Map.of(_played);
      await LocalStore.writeMap(key, data);
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final small = width < 600;
      final pad = math.max(small ? 14.0 : 28.0, (width - 1290) / 2);
      final available = width - pad * 2;
      final filtered = _games;
      final hero = _filter == _Filter.all;
      final games = filtered.where((g) => !hero || g != _spotlight).toList();
      final columns = available < 280
          ? 1
          : available < 590
          ? 2
          : available < 845
          ? 3
          : available < 1130
          ? 4
          : 5;
      final gap = small ? 12.0 : 18.0;
      final cell = (available - gap * (columns - 1)) / columns;
      final cover = (cell * .55).clamp(94.0, 166.0);
      final fontScale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final lines = cell < 232 * fontScale ? 2 : 1;
      final cardHeight = cover + 24 + fontScale * (lines * 21 + 38);
      final featured = _spotlight;
      final heading = Row(
        children: [
          Expanded(child: Text('Игры', style: AppText.display(small ? 30 : 38, height: 1.15))),
          Tooltip(
            message: 'Случайная игра',
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.text,
                backgroundColor: AppColors.surfaceHigh,
                padding: EdgeInsets.symmetric(horizontal: small ? 12 : 18),
              ),
              onPressed: filtered.isEmpty ? null : () => _open(filtered[_random.nextInt(filtered.length)]),
              icon: const Icon(Icons.casino_outlined, size: 19),
              label: Text(small ? 'Случайная' : 'Случайная игра'),
            ),
          ),
        ],
      );
      return CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, small ? 16 : 26, pad, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  if(AppTheme.spec.id==AppThemeId.paper) ...[const SizedBox(height:14),Divider(color:AppColors.text,thickness:1.5)],
                  SizedBox(height: small ? 14 : 20),
                  if (hero) ...[
                    _quickPicks(),
                    const SizedBox(height: 14),
                    _Feature(
                      game: featured,
                      index: _featured,
                      count: _features.length,
                      rotate: _rotate,
                      liked: _liked(featured),
                      onLike: () => _toggle(featured),
                      open: (n) => _open(featured, players: n),
                    ),
                    SizedBox(height: small ? 16 : 22),
                  ],
                  _Filters(current: _filter, onChanged: _select),
                  if (_filter == _Filter.quickDuel) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: Text('Короткий раунд на двоих', style: AppText.display(17))),
                        IconButton(
                          tooltip: 'Сбросить подбор',
                          onPressed: () => _select(_Filter.all),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ],
                  SizedBox(height: small ? 14 : 18),
                ],
              ),
            ),
          ),
          if (games.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.favorite_border_rounded, color: AppColors.gold, size: 36),
                      const SizedBox(height: 12),
                      Text(
                        'Добавляй игры в избранное сердечком на обложке.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textDim, fontSize: 16),
                      ),
                      TextButton(onPressed: () => _select(_Filter.all), child: const Text('Все игры')),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 40),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: cardHeight,
                  crossAxisSpacing: gap,
                  mainAxisSpacing: gap,
                ),
                itemCount: games.length,
                itemBuilder: (ctx, i) {
                  final game = games[i];
                  return _Card(
                    key: ValueKey(game.art),
                    game: game,
                    lines: lines,
                    height: cover,
                    liked: _liked(game),
                    onTap: () => _open(game),
                    onLike: () => _toggle(game),
                  );
                },
              ),
            ),
        ],
      );
    },
  );

  Widget _quickPicks() {
    final last = _last;
    final daily = _catalog.firstWhere((g) => g.art == Cover.daily);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ActionChip(
          avatar: Icon(Icons.calendar_today_outlined, size: 17, color: AppColors.gold),
          label: Text(daily.title),
          onPressed: () => _open(daily),
        ),
        ActionChip(
          avatar: Icon(Icons.bolt_rounded, size: 19, color: AppColors.gold),
          label: const Text('Быстро вдвоём'),
          tooltip: 'Короткие раунды для двух игроков',
          onPressed: () => _select(_Filter.quickDuel),
        ),
        ActionChip(
          avatar: Icon(Icons.explore_outlined, size: 18, color: AppColors.gold),
          label: const Text('Приключения'),
          onPressed: () => AdventureHub.show(context),
        ),
        if (last.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text('Недавно играли', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
          ),
          for (final g in last) ActionChip(label: Text(g.title), onPressed: () => _open(g)),
        ],
      ],
    );
  }
}

class _Filters extends StatelessWidget {
  final _Filter current;
  final ValueChanged<_Filter> onChanged;
  const _Filters({required this.current, required this.onChanged});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final useGrid = box.maxWidth < 735 * MediaQuery.textScalerOf(context).scale(14) / 14;
      final icons = !useGrid || box.maxWidth >= 450;
      final gap = box.maxWidth < 410 ? 6.0 : 9.0;
      Widget choice(_Filter filter, IconData icon, String text) {
        final selected = current == filter;
        return SizedBox(
          width: useGrid ? (box.maxWidth - 2 * gap) / 3 : null,
          child: Semantics(
            selected: selected,
            button: true,
            child: Material(
              color: selected ? AppColors.gold : AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: InkWell(
                onTap: () => onChanged(filter),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  height: 42,
                  padding: EdgeInsets.symmetric(horizontal: useGrid ? 7 : 15),
                  child: Center(
                    widthFactor: 1,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icons) ...[
                            Icon(icon, size: 17, color: selected ? AppColors.onGold : AppColors.text),
                            const SizedBox(width: 7),
                          ],
                          Text(
                            text,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: selected ? AppColors.onGold : AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return Wrap(
        spacing: gap,
        runSpacing: gap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          choice(_Filter.all, Icons.grid_view_rounded, 'Все'),
          choice(_Filter.recent, Icons.auto_awesome_outlined, 'Новинки'),
          choice(_Filter.liked, Icons.favorite_outline_rounded, 'Избранное'),
          choice(_Filter.solo, Icons.person_outline_rounded, 'Одному'),
          choice(_Filter.duo, Icons.people_alt_outlined, 'Вдвоём'),
          choice(_Filter.party, Icons.groups_outlined, 'Компанией'),
        ],
      );
    },
  );
}

class _Feature extends StatelessWidget {
  final _Game game;
  final int index, count;
  final bool liked;
  final ValueChanged<int?> open;
  final ValueChanged<int> rotate;
  final VoidCallback onLike;
  const _Feature({
    required this.game,
    required this.index,
    required this.count,
    required this.open,
    required this.rotate,
    required this.liked,
    required this.onLike,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final tight = box.maxWidth < 550;
      final motion = !MediaQuery.disableAnimationsOf(context);
      final pad = tight ? 16.0 : 28.0;
      final radius = BorderRadius.circular(tight ? AppRadius.medium : AppRadius.large);
      final textScale = MediaQuery.textScalerOf(context).scale(15) / 15;
      final height = (tight ? 222 : 272) + (textScale - 1).clamp(0.0, 2.0) * 95;
      return GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() > 50) rotate(v < 0 ? 1 : -1);
        },
        child: Material(
          color: const Color(0xFF0E1A32),
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: motion ? const Duration(milliseconds: 310) : Duration.zero,
                  layoutBuilder: (child, old) => Stack(fit: StackFit.expand, children: [...old, ?child]),
                  child: GameArtwork(game.art, key: ValueKey(game.art), featured: true),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF071122),
                        Color(tight ? 0xC4071122 : 0xF0081228),
                        const Color(0x00091227),
                      ],
                      stops: [0, tight ? 0.35 : .26, tight ? 0.84 : .63],
                    ),
                  ),
                ),
                Positioned(
                  left: pad,
                  top: pad,
                  right: box.maxWidth * (tight ? 0.27 : .49),
                  bottom: 58,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        game.count,
                        style: const TextStyle(
                          color: Color(0xFFC1D9F4),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: tight ? 6 : 10),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            game.title,
                            style: TextStyle(
                              fontFamily: AppTheme.spec.displayFont,
                              letterSpacing: -0.8,
                              fontSize: tight ? 30 : 42,
                              fontWeight: AppTheme.spec.displayWeight,
                              height: 1.16,
                              color: _white,
                            ),
                          ),
                        ),
                      ),
                      if (!tight) ...[
                        const SizedBox(height: 10),
                        Flexible(
                          child: Text(
                            game.about,
                            style: const TextStyle(fontSize: 15, height: 1.35, color: Color(0xFFC6D4EB)),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      SizedBox(height: tight ? 16 : 20),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            FilledButton.icon(
                              onPressed: () => open(game.bot ? 1 : null),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.gold,
                                foregroundColor: AppColors.onGold,
                                padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 13),
                              ),
                              icon: const Icon(Icons.play_arrow_rounded, size: 22),
                              label: Text(game.bot ? 'С ботом' : 'Играть'),
                            ),
                            if (game.bot) ...[
                              const SizedBox(width: 9),
                              OutlinedButton(
                                onPressed: () => open(2),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _white,
                                  backgroundColor: const Color(0xA0001220),
                                  side: const BorderSide(color: Colors.white54),
                                  padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
                                ),
                                child: const Text('На двоих'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: _Heart(liked: liked, onTap: onLike, title: game.title),
                ),
                Positioned(
                  left: pad,
                  right: 12,
                  bottom: 10,
                  child: Row(
                    children: [
                      for (int i = 0; i < count; i++)
                        AnimatedContainer(
                          duration: motion ? const Duration(milliseconds: 180) : Duration.zero,
                          width: i == index ? 22 : 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            color: i == index ? _white : Colors.white38,
                          ),
                        ),
                      const Spacer(),
                      for (final n in [-1, 1])
                        Padding(
                          padding: const EdgeInsets.only(left: 7),
                          child: IconButton.filled(
                            tooltip: n < 0 ? 'Предыдущая игра' : 'Следующая игра',
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0x8705122C),
                              foregroundColor: _white,
                            ),
                            onPressed: () => rotate(n),
                            icon: Icon(n < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

const _white = Colors.white;

class _Card extends StatefulWidget {
  final _Game game;
  final VoidCallback onTap, onLike;
  final int lines;
  final double height;
  final bool liked;
  const _Card({
    super.key,
    required this.game,
    required this.onTap,
    required this.onLike,
    required this.liked,
    required this.lines,
    required this.height,
  });
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final record = g.record;
    final radius = BorderRadius.circular(AppRadius.medium);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, hovered ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: radius,
          border: Border.all(color: hovered ? AppColors.gold : AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Material(
              type: MaterialType.transparency,
              child: Tooltip(
                waitDuration: const Duration(milliseconds: 650),
                message: g.about,
                child: InkWell(
                  onTap: widget.onTap,
                  borderRadius: radius,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: widget.height,
                        child: ClipRect(
                          child: AnimatedScale(
                            scale: hovered ? 1.055 : 1,
                            duration: duration,
                            curve: Curves.easeOut,
                            child: GameArtwork(g.art),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(13, 6, 11, 7),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Text(
                                  g.title,
                                  maxLines: widget.lines,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    height: 1.17,
                                    color: AppColors.text,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Icon(
                                    g.teams || g.max >= 3
                                        ? Icons.groups_outlined
                                        : g.max == 1
                                        ? Icons.person_outline_rounded
                                        : Icons.people_outline_rounded,
                                    color: AppColors.textDim,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      g.count,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                g.mode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (record != null)
              Positioned(
                left: 8,
                right: 8,
                top: widget.height - 31,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xe6121420),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            record,
                            style: const TextStyle(
                              color: Color(0xffffcf82),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              right: 5,
              top: 5,
              child: _Heart(liked: widget.liked, onTap: widget.onLike, title: g.title),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heart extends StatelessWidget {
  final bool liked;
  final VoidCallback onTap;
  final String title;
  const _Heart({required this.liked, required this.onTap, required this.title});
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: '${liked ? 'Убрать из избранного' : 'В избранное'} · $title',
    onPressed: onTap,
    style: IconButton.styleFrom(
      backgroundColor: const Color(0x75051122),
      foregroundColor: liked ? const Color(0xFFFF738B) : _white,
      iconSize: 18,
      minimumSize: const Size.square(34),
    ),
    icon: Icon(liked ? Icons.favorite_rounded : Icons.favorite_outline_rounded),
  );
}
