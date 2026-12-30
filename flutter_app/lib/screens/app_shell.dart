import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../diary/diary_screen.dart';
import '../core/organizer.dart';
import '../academy/academy_screen.dart';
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
/// На телефоне — нижняя панель из пяти пунктов: Сегодня, Кино, Книги,
/// Деньги (бюджет и поездки) и Ещё. Всё остальное открывается из «Ещё».
/// На широком экране места хватает — там боковая панель со всеми разделами.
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
    Organizer.watch.removeListener(_redraw);
    if (_session.refreshSections == _refresh) _session.refreshSections = null;
    super.dispose();
  }

  /// Выбранный раздел боковой панели (широкий экран).
  int _index = 0;
  final _visitedSections = {0};
  bool _collapsed = false;

  final _stackKey = GlobalKey();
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
    screen: MoreScreen(onOpen: _openName),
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
      screen: TodayScreen(onOpenMoney: () => _select(_budgetIndex)),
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
  ];

  int get _budgetIndex => _sections.indexWhere((s) => s.label == 'Бюджет');

  void _select(int index) {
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
    final extended = MediaQuery.sizeOf(context).width >= 1180;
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
    if (!wide) {
      return Scaffold(
        appBar: _buildAppBar(current, wide: false),
        bottomNavigationBar: _buildBottomBar(),
        body: content,
      );
    }

    // На широком экране навигация — главная примета темы.
    switch (AppTheme.spec.navStyle) {
      case NavStyle.rail:
      case NavStyle.floating:
        return Scaffold(
          body: Row(
            children: [
              _FloatingNav(
                sections: _sections,
                index: _index,
                onSelect: _select,
                extended: extended && !_collapsed,
                toggle: extended ? () => setState(() => _collapsed = !_collapsed) : null,
                sync: SyncBadge(current.repo(context)),
              ),
              Expanded(child: content),
            ],
          ),
        );
      case NavStyle.pills:
        return Scaffold(
          body: Column(
            children: [
              _PillsBar(sections: _sections, index: _index, onSelect: _select, sync: SyncBadge(current.repo(context))),
              Expanded(child: content),
            ],
          ),
        );
      case NavStyle.masthead:
        return Scaffold(
          body: Column(
            children: [
              _Masthead(sections: _sections, index: _index, onSelect: _select, sync: SyncBadge(current.repo(context))),
              Expanded(child: content),
            ],
          ),
        );
    }
  }

  PreferredSizeWidget _buildAppBar(_Section current, {required bool wide}) {
    return AppBar(
      toolbarHeight: 58,
      titleSpacing: wide ? 24 : 16,
      title: Row(
        children: [
          if (_tab == _moneyTab)
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SegmentedToggle<int>(
                  value: _index,
                  options: {_budgetIndex: 'Бюджет', _budgetIndex + 1: 'Поездки'},
                  onChanged: _select,
                ),
              ),
            )
          else if (_index == 0 || current == _more)
            Text(current.label, style: AppText.display(19, height: 1.2))
          else ...[
            const MonkeyMark(),
            const SizedBox(width: 8),
            Flexible(child: Text('Monkey', style: AppText.display(18))),
          ],
          const SizedBox(width: 12),
          SyncBadge(current.repo(context)),
        ],
      ),
      // Тонкая линия вместо тени: тень на тёмном фоне читается как грязь.
      bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1)),
      actions: [
        if (_index == 0)
          IconButton(
            tooltip: Organizer.private ? 'Показать суммы' : 'Скрыть суммы',
            onPressed: () => Organizer.set('privacy', !Organizer.private),
            icon: Icon(Organizer.private ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          ),
        const _ProfileMenu(),
        const SizedBox(width: 10),
      ],
    );
  }

  /// Нижняя панель телефона. Своя отрисовка подсветки — золотая «таблетка»
  /// под значком, как засечка в боковой панели на широком экране.
  Widget _buildBottomBar() {
    return Container(
      decoration: BoxDecoration(
        // В «Стекле» поверхность полупрозрачная — панели нужна плотность.
        color: AppTheme.spec.cardStyle == CardStyle.glass ? AppColors.sheet.withValues(alpha: 0.92) : AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: _BottomItem(section: _tabs[i], active: i == _tab, onTap: () => _selectTab(i)),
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
    return InkResponse(
      onTap: onTap,
      radius: 36,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: active ? 54 : 34,
            height: 30,
            decoration: BoxDecoration(
              color: active ? AppColors.goldWash(0.16) : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Icon(section.icon, size: 21, color: color),
          ),
          const SizedBox(height: 3),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                section.label,
                maxLines: 1,
                style: TextStyle(color: color, fontSize: 11, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Имя пользователя, выбор темы и выход.
class _ProfileMenu extends StatelessWidget {
  final bool extended;
  const _ProfileMenu({this.extended = false});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final name = session.displayName ?? session.username ?? 'Профиль';
    final current = AppTheme.notifier.value;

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

/// При сужении окна подписи уступают место содержимому.
class _FloatingNav extends StatelessWidget {
  final List<_Section> sections;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget sync;
  final bool extended;
  final VoidCallback? toggle;

  const _FloatingNav({
    required this.sections,
    required this.index,
    required this.onSelect,
    required this.sync,
    required this.extended,
    required this.toggle,
  });

  @override
  Widget build(BuildContext context) {
    final classic = AppTheme.spec.navStyle == NavStyle.rail;
    final short = MediaQuery.sizeOf(context).height < 780;
    return Container(
      width: extended ? (classic ? 226 : 208) : (classic ? 80 : 72),
      margin: classic ? EdgeInsets.zero : const EdgeInsets.fromLTRB(18, 18, 0, 18),
      padding: EdgeInsets.symmetric(horizontal: extended ? 14 : 8, vertical: classic ? 22 : 12),
      decoration: classic
          ? BoxDecoration(
              color: const Color(0xff141518),
              border: Border(right: BorderSide(color: AppColors.border)),
            )
          : BoxDecoration(
              color: const Color(0x80221B32),
              border: Border.all(color: const Color(0x26FFFFFF)),
              borderRadius: BorderRadius.circular(AppRadius.large),
            ),
      child: Column(
        children: [
          if (MediaQuery.sizeOf(context).height > 250) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (extended || toggle == null) const MonkeyMark(),
                if (extended) ...[
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text('Monkey', style: AppText.display(21), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
                if (toggle != null)
                  IconButton(
                    tooltip: extended ? 'Свернуть меню' : 'Развернуть меню',
                    onPressed: toggle,
                    color: AppColors.textDim,
                    icon: Icon(extended ? Icons.menu_open_rounded : Icons.menu_rounded, size: 21),
                  ),
              ],
            ),
            SizedBox(height: short ? 6 : 22),
          ],
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (var i = 0; i < sections.length; i++) ...[
                    if (sections[i].screen is TasksScreen || sections[i].screen is MoviesScreen)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Divider(height: short ? 14 : 30, color: AppColors.border),
                      ),
                    _entry(context, i, short),
                  ],
                ],
              ),
            ),
          ),
          sync,
          Divider(height: short ? 16 : 26, color: AppColors.border),
          SizedBox(height: 42, child: _ProfileMenu(extended: extended)),
        ],
      ),
    );
  }

  Widget _entry(BuildContext context, int i, bool short) {
    final active = i == index;
    final section = sections[i];
    final color = active ? AppColors.gold : const Color(0xD9FFFFFF);
    final radius = BorderRadius.circular(14);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Tooltip(
        message: extended ? '' : section.label,
        waitDuration: const Duration(milliseconds: 300),
        child: Semantics(
          selected: active,
          button: true,
          child: Material(
            borderRadius: radius,
            color: active ? AppColors.goldWash(.13) : Colors.transparent,
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 155),
            child: InkWell(
              borderRadius: radius,
              onTap: () => onSelect(i),
              child: SizedBox(
                height: short ? 40 : 46,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (extended) const SizedBox(width: 13),
                    Icon(section.icon, color: color, size: 21),
                    if (extended) ...[
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                          section.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 15,
                            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (active) Icon(Icons.circle, size: 6, color: color),
                      const SizedBox(width: 14),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillsBar extends StatelessWidget {
  final List<_Section> sections;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget sync;

  const _PillsBar({required this.sections, required this.index, required this.onSelect, required this.sync});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 16, 22, 8),
        child: Row(
          children: [
            Text('monkey', style: AppText.display(22)),
            const SizedBox(width: 28),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      boxShadow: const [BoxShadow(color: Color(0x0F111318), blurRadius: 3, offset: Offset(0, 1))],
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < sections.length; i++)
                          InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            onTap: () => onSelect(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                              decoration: BoxDecoration(
                                color: i == index ? AppColors.text : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                sections[i].label,
                                style: TextStyle(
                                  color: i == index ? AppColors.surface : AppColors.textDim,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            sync,
            const SizedBox(width: 8),
            _ProfileMenu(),
          ],
        ),
      ),
    );
  }
}

/// «Ночная газета»: шапка издания, двойная линейка и рубрики.
class _Masthead extends StatelessWidget {
  final List<_Section> sections;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget sync;

  const _Masthead({required this.sections, required this.index, required this.onSelect, required this.sync});

  static const _weekdays = ['понедельник', 'вторник', 'среда', 'четверг', 'пятница', 'суббота', 'воскресенье'];
  static const _months = [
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

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final issue = now.difference(DateTime(now.year)).inDays + 1;
    final session = context.watch<Session>();
    final name = session.displayName ?? session.username ?? '';

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 14, 32, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Monkey', style: AppText.display(44, height: 1)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        now.hour >= 17 ? 'Вечерний выпуск № $issue' : 'Выпуск № $issue',
                        style: TextStyle(color: AppColors.text, fontSize: 13),
                      ),
                      Text(
                        '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]} ${now.year}'
                        '${name.isEmpty ? '' : ' · для $name'}',
                        style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                sync,
                _ProfileMenu(),
              ],
            ),
            const SizedBox(height: 10),
            // Двойная линейка под названием — как у настоящей газеты.
            Container(height: 1, color: AppColors.border),
            const SizedBox(height: 2),
            Container(height: 1, color: AppColors.border),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < sections.length; i++)
                    InkWell(
                      onTap: () => onSelect(i),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 11, 26, 9),
                        child: Container(
                          padding: const EdgeInsets.only(bottom: 3),
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: i == index ? AppColors.gold : Colors.transparent)),
                          ),
                          child: Text(
                            sections[i].label,
                            style: TextStyle(color: i == index ? AppColors.gold : AppColors.textDim, fontSize: 14),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
          ],
        ),
      ),
    );
  }
}
