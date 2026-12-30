import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../diary/diary_screen.dart';
import '../core/organizer.dart';
import '../academy/academy_screen.dart';
import '../adventures/adventure_hub.dart';
import '../data/book_repository.dart';
import '../data/budget_repository.dart';
import '../data/discover_repository.dart';
import '../data/goal_repository.dart';
import '../data/local_first_repository.dart';
import '../data/movie_repository.dart';
import '../data/notebook_repository.dart';
import '../data/profile_repository.dart';
import '../data/task_repository.dart';
import '../data/trip_repository.dart';
import '../data/wishlist_repository.dart';
import '../data/warm_up.dart';
import '../games/games_screen.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/connection_dialog.dart';
import '../widgets/monkey_mark.dart';
import 'books_screen.dart';
import 'budget_screen.dart';
import 'goals_screen.dart';
import 'hub_screens.dart';
import 'movies_screen.dart';
import 'notebook_screen.dart';
import 'offline_screen.dart';
import 'overview_screen.dart';
import 'tasks_screen.dart';
import 'today_screen.dart';
import 'trips_screen.dart';
import 'wishlist_screen.dart';

/// Один раздел приложения.
class _Section {
  final String label;
  final IconData icon;
  final Widget screen;

  /// Репозиторий раздела — из него берётся состояние синхронизации в шапке.
  final LocalFirstRepository Function(BuildContext) repo;

  const _Section({required this.label, required this.icon, required this.screen, required this.repo});
}

/// Каркас приложения.
///
/// На телефоне — нижняя панель из пяти пунктов: Сегодня, Кино, Языки,
/// Деньги (бюджет и поездки) и Ещё. Всё остальное открывается из «Ещё».
/// На ПК способ навигации зависит от выбранной темы.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final Session _session;
  late final Future<void> Function(Set<String>) _refresh;
  @override
  void initState() {
    super.initState();
    _session = context.read<Session>();
    Organizer.watch.addListener(_redraw);
    _refresh = (groups) => refreshSections(context, groups);
    _session.refreshSections = _refresh;
    // Первый кадр рисуется из кэша, а свежие данные подтягиваются следом.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) warmUp(context);
    });
  }

  @override
  void dispose() {
    _shellFocus.dispose();
    Organizer.watch.removeListener(_redraw);
    if (_session.refreshSections == _refresh) _session.refreshSections = null;
    super.dispose();
  }

  /// Выбранный раздел боковой панели (широкий экран).
  int _index = 0;
  final _visitedSections = {0};
  bool _collapsed = false;

  final _stackKey = GlobalKey();
  final _shellFocus = FocusNode(debugLabel: 'Monkey App');
  void _redraw() {
    if (mounted) setState(() {});
  }

  static const _moneyTab = 3;
  final _money = _Section(
    label: 'Деньги',
    icon: Icons.account_balance_wallet_outlined,
    screen: const MoneyScreen(),
    repo: (c) => c.watch<BudgetRepository>(),
  );
  late final _more = _Section(
    label: 'Ещё',
    icon: Icons.grid_view_outlined,
    screen: MoreScreen(onOpen: _openName, profile: const _ProfileMenu(), onSearch: _search),
    repo: (c) => c.watch<NotebookRepository>(),
  );
  List<_Section> get _tabs => [
    _sections.first,
    for (final p in Organizer.pins(Organizer.data)) _sections.firstWhere((s) => s.label == p),
    _money,
    _more,
  ];
  int get _tab {
    if (_index == _budgetIndex || _index == _budgetIndex + 1) return _moneyTab;
    if (_index >= _sections.length) return 4;
    final i = _tabs.indexOf(_sections[_index]);
    return i < 0 ? 4 : i;
  }

  void _openName(String name) {
    final i = _sections.indexWhere((s) => s.label == name);
    if (i >= 0) _select(i);
  }

  late final _sections = <_Section>[
    _Section(
      label: 'Сегодня',
      icon: Icons.wb_sunny_outlined,
      screen: TodayScreen(
        onOpenMoney: () => _select(_budgetIndex),
        onSearch: _search,
        profile: Builder(
          builder: (c) => MediaQuery.sizeOf(c).width < 900 ? const _ProfileMenu() : const SizedBox.shrink(),
        ),
        sync: Builder(
          builder: (c) =>
              MediaQuery.sizeOf(c).width < 900 ? SyncBadge(c.watch<TaskRepository>()) : const SizedBox.shrink(),
        ),
      ),
      repo: (c) => c.watch<TaskRepository>(),
    ),
    _Section(
      label: 'Обзор',
      icon: Icons.auto_awesome_outlined,
      screen: const OverviewScreen(),
      repo: (c) => c.watch<DiscoverRepository>(),
    ),
    _Section(
      label: 'Задачи',
      icon: Icons.check_circle_outline,
      screen: const TasksScreen(),
      repo: (c) => c.watch<TaskRepository>(),
    ),
    _Section(
      label: 'Дневник',
      icon: Icons.auto_stories_outlined,
      screen: const DiaryScreen(),
      repo: (c) => c.watch<ProfileRepository>(),
    ),
    _Section(
      label: 'Тетрадь',
      icon: Icons.sticky_note_2_outlined,
      screen: const NotebookScreen(),
      repo: (c) => c.watch<NotebookRepository>(),
    ),
    _Section(
      label: 'Цели',
      icon: Icons.flag_outlined,
      screen: const GoalsScreen(),
      repo: (c) => c.watch<GoalRepository>(),
    ),
    _Section(
      label: 'Бюджет',
      icon: Icons.account_balance_wallet_outlined,
      screen: const BudgetScreen(),
      repo: (c) => c.watch<BudgetRepository>(),
    ),
    _Section(
      label: 'Поездки',
      icon: Icons.flight_takeoff_rounded,
      screen: const TripsScreen(),
      repo: (c) => c.watch<TripRepository>(),
    ),
    _Section(
      label: 'Желания',
      icon: Icons.card_giftcard_outlined,
      screen: const WishlistScreen(),
      repo: (c) => c.watch<WishlistRepository>(),
    ),
    _Section(
      label: 'Кино',
      icon: Icons.movie_outlined,
      screen: const MoviesScreen(),
      repo: (c) => c.watch<MovieRepository>(),
    ),
    _Section(
      label: 'Книги',
      icon: Icons.menu_book_outlined,
      screen: const BooksScreen(),
      repo: (c) => c.watch<BookRepository>(),
    ),
    _Section(
      label: 'Языки',
      icon: Icons.translate_rounded,
      screen: const AcademyScreen(),
      repo: (c) => c.watch<ProfileRepository>(),
    ),
    _Section(
      label: 'Игры',
      icon: Icons.sports_esports_outlined,
      screen: const GamesScreen(),
      // Игры локальные: синхронизировать нечего, индикатор берём у профиля.
      repo: (c) => c.watch<ProfileRepository>(),
    ),
    _Section(
      label: 'Приключения',
      icon: Icons.explore_outlined,
      screen: const AdventureHub(),
      repo: (c) => c.watch<ProfileRepository>(),
    ),
  ];

  int get _budgetIndex => _sections.indexWhere((s) => s.label == 'Бюджет');

  void _select(int index) {
    if (index == _index) return;
    _shellFocus.requestFocus();
    setState(() {
      _index = index;
      _visitedSections.add(index);
    });
  }

  void _selectTab(int index) {
    if (index == 4) {
      _select(_sections.length);
      return;
    }
    if (index == _moneyTab) {
      _select(_budgetIndex);
      return;
    }
    _select(_sections.indexOf(_tabs[index]));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final all = [..._sections, _more];
    final current = all[_index];
    final content = _SectionTransition(
      index: _index,
      child: IndexedStack(
        key: _stackKey,
        index: _index,
        children: [
          for (var i = 0; i < all.length; i++)
            if (_visitedSections.contains(i))
              TickerMode(enabled: i == _index, child: all[i].screen)
            else
              const SizedBox.shrink(),
        ],
      ),
    );
    final sync = SyncBadge(current.repo(context));
    final theme = AppTheme.spec;
    final pulse = theme.id == AppThemeId.bento;
    final money = _tab == _moneyTab;
    final hasHeader = _index == 0 || current == _more;
    final nav = _StudioNav(
      sections: all,
      index: _index,
      onSelect: _select,
      sync: sync,
      compact: _collapsed,
      onToggle: () => setState(() => _collapsed = !_collapsed),
      onSearch: _search,
    );
    final body = SafeArea(
      bottom: wide,
      child: wide
          ? Flex(
              direction: pulse ? Axis.vertical : Axis.horizontal,
              children: [
                nav,
                Expanded(child: content),
              ],
            )
          : Column(
              children: [
                if (money)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 2),
                    child: Row(
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SegmentedToggle<int>(
                              value: _index,
                              options: {_budgetIndex: 'Бюджет', _budgetIndex + 1: 'Поездки'},
                              onChanged: _select,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(fit: BoxFit.scaleDown, child: sync),
                          ),
                        ),
                        const _ProfileMenu(),
                      ],
                    ),
                  ),
                Expanded(child: content),
                if (!money && !hasHeader) sync,
              ],
            ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _search,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _search,
      },
      child: Focus(
        focusNode: _shellFocus,
        autofocus: true,
        skipTraversal: true,
        child: Scaffold(body: body, bottomNavigationBar: wide ? null : _buildBottomBar()),
      ),
    );
  }

  Future<void> _search() async {
    final index = await showDialog<int>(
      context: context,
      builder: (_) => _SectionSearch(sections: [..._sections, _more]),
    );
    if (mounted && index != null) _select(index);
  }

  Widget _buildBottomBar() {
    final tabs = _tabs;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: switch (AppTheme.spec.id) {
          AppThemeId.paper => const Color(0xFFF0EBDC),
          AppThemeId.bento => AppColors.surface,
          _ => const Color(0xFF111820),
        },
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: _BottomItem(section: tabs[i], active: i == _tab, onTap: () => _selectTab(i)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Only the incoming page moves. The stack (including focused controls and
/// scroll positions) stays mounted across navigation and rapid reversals.
class _SectionTransition extends StatefulWidget {
  final int index;
  final Widget child;
  const _SectionTransition({required this.index, required this.child});

  @override
  State<_SectionTransition> createState() => _SectionTransitionState();
}

class _SectionTransitionState extends State<_SectionTransition> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 190));
  double _direction = 1;

  @override
  void didUpdateWidget(_SectionTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = Curves.easeOutCubic.transform(_controller.value);
      return Transform.translate(
        offset: Offset(0, (1 - t) * 9 * _direction),
        child: Opacity(opacity: .7 + .3 * t, child: child),
      );
    },
  );
}

class _BottomItem extends StatelessWidget {
  final _Section section;
  final bool active;
  final VoidCallback onTap;

  const _BottomItem({required this.section, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.gold : AppColors.textDim;
    final paper = AppTheme.spec.id == AppThemeId.paper;
    final pulse = AppTheme.spec.id == AppThemeId.bento;
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (paper)
              Positioned(
                top: 0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  color: AppColors.gold,
                  width: active ? 38 : 0,
                  height: 3,
                ),
              ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 190),
                  curve: Curves.easeOut,
                  width: 44,
                  height: 29,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    color: pulse && active ? AppColors.gold : Colors.transparent,
                  ),
                  child: Icon(section.icon, size: 22, color: pulse && active ? AppColors.onGold : color),
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      section.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileMenu extends StatelessWidget {
  final bool extended;
  const _ProfileMenu({this.extended = false});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final name = session.displayName ?? session.username ?? 'Профиль';
    final current = AppTheme.spec.id;

    return PopupMenuButton<String>(
      color: AppColors.sheet,
      tooltip: name,
      offset: const Offset(0, 44),
      onSelected: (value) {
        if (value == 'syncAll') {
          final messenger = ScaffoldMessenger.of(context);
          final user = session.userId;
          session.syncAll().then((_) {
            if (messenger.mounted && session.userId == user) {
              messenger.showSnackBar(SnackBar(content: Text(session.budgetStatus.value)));
            }
          });
        }
        if (value == 'organize') customizeHome(context);
        if (value == 'downloads') {
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const OfflineScreen()));
        }
        if (value == 'network') showConnectionDialog(context);
        if (value == 'logout') _confirmLogout(context);
        if (value.startsWith('theme:')) {
          final id = AppThemeId.values.byName(value.substring(6));
          AppTheme.select(id);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(name, style: TextStyle(color: AppColors.textDim, fontSize: 13)),
        ),
        const PopupMenuDivider(),
        if (session.syncBudget != null)
          PopupMenuItem(
            value: 'syncAll',
            child: ValueListenableBuilder<String>(
              valueListenable: session.budgetStatus,
              builder: (_, status, _) => Row(
                children: [
                  const Icon(Icons.sync_rounded, size: 19),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Синхронизировать всё'),
                        ValueListenableBuilder<Set<String>>(
                          valueListenable: session.syncProblems,
                          builder: (_, issues, _) => Text(
                            issues.isEmpty ? status : 'Повторить · ${issues.join(", ")}',
                            style: TextStyle(color: issues.isEmpty ? AppColors.textDim : AppColors.gold, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const PopupMenuItem(value: 'organize', child: Text('Главная и меню телефона')),
        if (!kIsWeb)
          const PopupMenuItem(
            enabled: false,
            child: Text('Загрузки хранятся на этом устройстве', style: TextStyle(fontSize: 12)),
          ),
        PopupMenuItem(enabled: false, height: 30, child: Text('ТЕМА', style: kEyebrowStyle)),
        for (final spec in AppTheme.specs.values)
          PopupMenuItem(
            value: 'theme:${spec.id.name}',
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: spec.id == current ? Icon(Icons.check, size: 18, color: AppColors.gold) : null,
                ),
                const SizedBox(width: 8),
                Text(spec.name, style: TextStyle(color: AppColors.text)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        if (!kIsWeb) const PopupMenuItem(value: 'downloads', child: Text('Загрузки')),
        const PopupMenuItem(value: 'network', child: Text('Подключение')),
        PopupMenuItem(
          value: 'logout',
          child: Text('Выйти', style: TextStyle(color: AppColors.red)),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: extended
            ? Row(
                children: [
                  _Avatar(name: name),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                  ),
                  Icon(Icons.unfold_more_rounded, size: 18, color: AppColors.textDim),
                ],
              )
            : _Avatar(name: name),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final session = context.read<Session>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.sheet,
        title: Text('Выйти?', style: TextStyle(color: AppColors.text, fontSize: 17)),
        content: Text(
          'Кэш очистится. После входа данные загрузятся заново. Сохранённые видео останутся на устройстве для этого аккаунта.',
          style: TextStyle(color: AppColors.textDim),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (ok == true) await session.signOut();
  }
}

/// Кружок с первой буквой имени.
class _Avatar extends StatelessWidget {
  final String name;

  const _Avatar({required this.name});

  static const double radius = 15;

  @override
  Widget build(BuildContext context) {
    final bento = AppTheme.spec.id == AppThemeId.bento;
    return CircleAvatar(
      radius: radius,
      backgroundColor: bento ? AppColors.text : AppColors.goldDim.withValues(alpha: 0.25),
      child: Text(
        name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
        style: TextStyle(
          color: bento ? AppColors.surface : AppColors.gold,
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.85,
        ),
      ),
    );
  }
}

// ─── Навигация широкого экрана по темам ─────────────────────────────

String _navTitle(_Section section) => section.label == 'Бюджет' ? 'Деньги' : section.label;

class _StudioNav extends StatelessWidget {
  final List<_Section> sections;
  final int index;
  final ValueChanged<int> onSelect;
  final bool compact;
  final VoidCallback onToggle, onSearch;
  final Widget sync;
  const _StudioNav({
    required this.sections,
    required this.index,
    required this.onSelect,
    required this.compact,
    required this.onToggle,
    required this.sync,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pulse = AppTheme.spec.navStyle == NavStyle.pills;
    final paper = AppTheme.spec.navStyle == NavStyle.masthead;
    final small = compact && !pulse;
    final frame = !pulse && !paper;
    final labels = pulse
        ? const ['Сегодня', 'Задачи', 'Бюджет', 'Поездки', 'Кино', 'Языки', 'Ещё']
        : const ['Сегодня', 'Кино', 'Бюджет', 'Задачи', 'Поездки', 'Языки', 'Ещё'];
    final roomy = size.width >= 1220;
    final toggle = IconButton(
      tooltip: small ? 'Развернуть меню' : 'Свернуть меню',
      onPressed: onToggle,
      icon: Icon(
        small ? Icons.keyboard_double_arrow_right : Icons.keyboard_double_arrow_left,
        color: AppColors.textDim,
        size: 19,
      ),
    );
    final search = IconButton(
      tooltip: 'Найти раздел  ·  Ctrl + K',
      onPressed: onSearch,
      icon: Icon(Icons.search_rounded, color: AppColors.textDim, size: 22),
    );
    Widget entry(String name) {
      final i = sections.indexWhere((s) => s.label == name);
      final section = sections[i];
      final label = _navTitle(section);
      final active = i == index || (!paper && name == 'Ещё' && !labels.contains(sections[index].label));
      final color = active
          ? (paper ? AppColors.onGold : AppColors.gold)
          : paper
          ? AppColors.text
          : AppColors.textDim;
      final icon = Icon(section.icon, size: frame ? 23 : 19, color: color);
      final text = Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: frame ? 12 : 14,
          color: color,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
        ),
      );
      final radius = BorderRadius.circular(
        frame
            ? 19
            : paper
            ? 4
            : 0,
      );
      return Semantics(
        selected: active,
        button: true,
        child: Tooltip(
          message: label,
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: frame
                  ? 3
                  : paper
                  ? 1
                  : 0,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: radius,
                onTap: () => onSelect(i),
                child: AnimatedContainer(
                  duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
                  alignment: Alignment.center,
                  height: pulse
                      ? 68
                      : frame && !small
                      ? (size.height < 780 ? 57 : 68)
                      : 43,
                  decoration: BoxDecoration(
                    borderRadius: pulse ? null : radius,
                    border: pulse
                        ? Border(bottom: BorderSide(color: active ? color : Colors.transparent, width: 3))
                        : null,
                    color: !active || pulse
                        ? Colors.transparent
                        : paper
                        ? AppColors.gold
                        : AppColors.goldWash(.1),
                  ),
                  child: small
                      ? icon
                      : frame
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [icon, const SizedBox(height: 4), text],
                          ),
                        )
                      : Row(
                          mainAxisAlignment: pulse ? MainAxisAlignment.center : MainAxisAlignment.start,
                          children: [
                            if (paper) const SizedBox(width: 13),
                            if (paper || roomy) ...[icon, const SizedBox(width: 9)],
                            Flexible(
                              child: FittedBox(fit: BoxFit.scaleDown, child: text),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget brand() => InkWell(
      onTap: () => onSelect(0),
      borderRadius: BorderRadius.circular(10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulse)
            Transform.rotate(
              angle: -.09,
              child: Container(
                width: 33,
                height: 33,
                padding: const EdgeInsets.all(3),
                color: AppColors.gold,
                child: const MonkeyMark(inverted: true),
              ),
            )
          else
            SizedBox.square(
              dimension: frame && !small ? 46 : 36,
              child: const FittedBox(child: MonkeyMark()),
            ),
          if (!small && (paper || pulse && roomy)) ...[
            const SizedBox(width: 10),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(paper ? 'Monkey' : 'monkey', style: AppText.display(25)),
              ),
            ),
          ],
        ],
      ),
    );
    if (pulse) {
      return Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: const Color(0xFF101421),
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            brand(),
            SizedBox(width: roomy ? 38 : 18),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: Row(children: [for (final n in labels) Expanded(child: entry(n))]),
                ),
              ),
            ),
            const SizedBox(width: 12),
            sync,
            search,
            if (roomy) const SizedBox(width: 145, child: _ProfileMenu(extended: true)) else const _ProfileMenu(),
          ],
        ),
      );
    }
    return Container(
      width: small
          ? 66
          : paper
          ? (size.width > 1100 ? 226 : 184)
          : 103,
      decoration: BoxDecoration(
        color: paper ? const Color(0xFFF0EBDC) : const Color(0xFF0C1016),
        border: Border(right: BorderSide(color: AppColors.border.withValues(alpha: .7))),
      ),
      child: Column(
        children: [
          Padding(padding: EdgeInsets.fromLTRB(small ? 4 : 12, 18, small ? 4 : 12, 14), child: brand()),
          Expanded(
            child: ListView(
              primary: false,
              padding: EdgeInsets.symmetric(horizontal: small ? 5 : 11),
              children: [
                if (frame)
                  for (final n in labels) entry(n)
                else
                  for (final group in const {
                    'Мой день': ['Сегодня', 'Дневник', 'Задачи', 'Тетрадь', 'Цели'],
                    'Планы': ['Бюджет', 'Поездки', 'Желания'],
                    'Для себя': ['Кино', 'Языки', 'Книги', 'Игры', 'Приключения', 'Обзор', 'Ещё'],
                  }.entries) ...[
                    if (!small)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 16, 4, 6),
                        child: Text(
                          group.key.toUpperCase(),
                          style: kEyebrowStyle.copyWith(color: AppColors.textDim, fontSize: 10),
                        ),
                      )
                    else
                      const Padding(padding: EdgeInsets.symmetric(vertical: 5), child: Divider()),
                    for (final n in group.value) entry(n),
                  ],
              ],
            ),
          ),
          FittedBox(fit: BoxFit.scaleDown, child: sync),
          if (small) ...[
            search,
            toggle,
          ] else
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [search, toggle]),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: _ProfileMenu(extended: paper && !small),
          ),
        ],
      ),
    );
  }
}

class _SectionSearch extends StatefulWidget {
  final List<_Section> sections;
  const _SectionSearch({required this.sections});
  @override
  State<_SectionSearch> createState() => _SectionSearchState();
}

class _SectionSearchState extends State<_SectionSearch> {
  String query = '';
  List<_Section> _results(String input) {
    final key = input.toLowerCase().trim().replaceAll('ё', 'е');
    return widget.sections
        .where((s) => ('${s.label} ${_navTitle(s)}').toLowerCase().replaceAll('ё', 'е').contains(key))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final found = _results(query);
    void open(_Section s) => Navigator.pop(context, widget.sections.indexOf(s));
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 550),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              onChanged: (s) => setState(() => query = s),
              onSubmitted: (text) {
                final result = _results(text).firstOrNull;
                if (result != null) open(result);
              },
              decoration: InputDecoration(
                hintText: 'Найти раздел',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: CloseButton(onPressed: () => Navigator.pop(context)),
              ),
            ),
            Flexible(
              child: found.isEmpty
                  ? const Padding(padding: EdgeInsets.all(24), child: Text('Раздел не найден'))
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final s in found)
                          ListTile(
                            leading: Icon(s.icon, color: AppColors.gold),
                            title: Text(s.label),
                            trailing: const Icon(Icons.north_west_rounded, size: 17),
                            onTap: () => open(s),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
