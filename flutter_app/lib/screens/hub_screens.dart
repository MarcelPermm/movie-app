import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../games/games_screen.dart';
import '../adventures/adventure_hub.dart';
import '../academy/academy_screen.dart';
import '../theme.dart';
import '../diary/diary_screen.dart';
import '../core/organizer.dart';
import 'movies_screen.dart';
import 'books_screen.dart';
import '../widgets/sub_tabs.dart';
import 'budget_screen.dart';
import 'goals_screen.dart';
import 'notebook_screen.dart';
import 'offline_screen.dart';
import 'overview_screen.dart';
import 'tasks_screen.dart';
import 'tonight_screen.dart';
import 'trips_screen.dart';
import 'wishlist_screen.dart';
import 'wrapped_screen.dart';

/// «Деньги» на телефоне: бюджет месяца и поездки — две стороны одних денег.
class MoneyScreen extends StatelessWidget {
  const MoneyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SubTabView(
      tabs: [
        SubTab(label: 'Бюджет', builder: (_) => const BudgetScreen()),
        SubTab(label: 'Поездки', builder: (_) => const TripsScreen()),
      ],
    );
  }
}

/// Раздел, открытый из «Ещё» поверх нижней панели.
///
/// Сами экраны рисуют свой заголовок (SectionHeader), поэтому у шапки
/// только кнопка «назад» — без дублирования названия.
Route<void> sectionRoute(Widget screen) => MaterialPageRoute(
  builder: (_) => Scaffold(appBar: AppBar(), body: screen),
);

class _MoreItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final Route<void> Function() route;

  const _MoreItem(this.icon, this.title, this.subtitle, this.route);
}

/// «Ещё»: всё, что не поместилось в нижнюю панель.
class MoreScreen extends StatelessWidget {
  final ValueChanged<String>? onOpen;
  final Widget? profile;
  final VoidCallback? onSearch;
  const MoreScreen({super.key, this.onOpen, this.profile, this.onSearch});

  static final _items = [
    _MoreItem(Icons.sports_esports_outlined, 'Игры', 'Одному или в компании', () => sectionRoute(const GamesScreen())),
    _MoreItem(
      Icons.account_balance_wallet_outlined,
      'Бюджет',
      'Траты и лимиты',
      () => sectionRoute(const BudgetScreen()),
    ),
    _MoreItem(Icons.flight_takeoff_rounded, 'Поездки', 'Маршрут и расходы', () => sectionRoute(const TripsScreen())),
    _MoreItem(
      Icons.explore_outlined,
      'Приключения',
      'Шесть интерактивных историй',
      () => sectionRoute(const AdventureHub()),
    ),
    _MoreItem(Icons.movie_outlined, 'Кино', 'Просмотр и списки', () => sectionRoute(const MoviesScreen())),
    _MoreItem(Icons.menu_book_outlined, 'Книги', 'Чтение и дневник', () => sectionRoute(const BooksScreen())),
    if (!kIsWeb)
      _MoreItem(
        Icons.download_for_offline_outlined,
        'Загрузки',
        'Кино и сериалы без интернета',
        () => MaterialPageRoute<void>(builder: (_) => const OfflineScreen()),
      ),
    _MoreItem(Icons.translate_rounded, 'Языки', 'Английский и испанский', () => sectionRoute(const AcademyScreen())),
    _MoreItem(
      Icons.auto_awesome_outlined,
      'Обзор кино',
      'Популярное, подборки, «для тебя»',
      () => sectionRoute(const OverviewScreen()),
    ),
    _MoreItem(
      Icons.check_circle_outline,
      'Задачи',
      'На день и цели недели, личное и работа',
      () => sectionRoute(const TasksScreen()),
    ),
    _MoreItem(
      Icons.auto_stories_outlined,
      'Дневник',
      'Настроение, записи и итоги недели',
      () => sectionRoute(const DiaryScreen()),
    ),
    _MoreItem(Icons.menu_book_outlined, 'Тетрадь', 'Заметки и списки', () => sectionRoute(const NotebookScreen())),
    _MoreItem(Icons.flag_outlined, 'Цели', 'На неделю, месяц и год', () => sectionRoute(const GoalsScreen())),
    _MoreItem(
      Icons.card_giftcard_outlined,
      'Желания',
      'Виш-лист, друзья, складчина',
      () => sectionRoute(const WishlistScreen()),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final year = now.month == 1 ? now.year - 1 : now.year;
    return ListenableBuilder(
      listenable: Organizer.watch,
      builder: (context, _) {
        final pinned = Organizer.pins(Organizer.data);
        return LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 850;
            final gap = wide ? 30.0 : 16.0;
            Widget group(String title, List<String> names) {
              final items = [
                for (final n in names)
                  for (final item in _items)
                    if (n == item.title && (wide || !pinned.contains(n))) item,
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 23),
                  Text(title, style: AppText.display(wide ? 23 : 20, height: 1.3)),
                  const SizedBox(height: 10),
                  Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final item in items) ...[
                          if (item != items.first) const Divider(indent: 52),
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                            leading: Icon(item.icon, color: AppColors.gold),
                            horizontalTitleGap: 10,
                            title: Text(
                              item.title,
                              style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(item.subtitle, style: TextStyle(color: AppColors.textDim, fontSize: 12.5)),
                            trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textDim, size: 18),
                            onTap: () {
                              if (onOpen == null || item.title == 'Загрузки') {
                                Navigator.of(context).push(item.route());
                              } else {
                                onOpen!(item.title == 'Обзор кино' ? 'Обзор' : item.title);
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            }

            final day = group('Мой день', ['Дневник', 'Задачи', 'Тетрадь', 'Цели']);
            final plan = group('Планы', ['Бюджет', 'Поездки', 'Желания']);
            final personal = group('Для себя', [
              'Кино',
              'Языки',
              'Книги',
              'Игры',
              'Приключения',
              'Обзор кино',
              'Загрузки',
            ]);
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(gap, gap, gap, 44),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Все разделы', style: AppText.display(wide ? 38 : 26, height: 1.2))),
                          if (onSearch != null)
                            IconButton(tooltip: 'Найти раздел', icon: const Icon(Icons.search), onPressed: onSearch),
                          if (!wide && profile != null) profile!,
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text('ОФОРМЛЕНИЕ', style: kEyebrowStyle),
                      const SizedBox(height: 9),
                      const ThemePicker(),
                      const SizedBox(height: 6),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.tune_rounded),
                        title: const Text('Главная и меню'),
                        subtitle: Text(pinned.join('  ·  ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => customizeHome(context),
                      ),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: Column(children: [day, plan])),
                            const SizedBox(width: 20),
                            Expanded(child: personal),
                          ],
                        )
                      else ...[
                        day,
                        plan,
                        personal,
                      ],
                      const SizedBox(height: 22),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _Feature(
                              icon: Icons.local_movies_outlined,
                              title: 'На вечер',
                              colors: featureColors(FeatureTone.tonight),
                              onTap: () =>
                                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TonightScreen())),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _Feature(
                              icon: Icons.auto_awesome_rounded,
                              title: 'Итоги $year',
                              colors: featureColors(FeatureTone.wrapped),
                              onTap: () => Navigator.of(
                                context,
                              ).push(MaterialPageRoute(builder: (_) => WrappedScreen(year: year))),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppThemeId>(
    valueListenable: AppTheme.notifier,
    builder: (context, _, _) => LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > 670;
        return Row(
          children: [
            for (final t in AppTheme.specs.values) ...[
              if (t != AppTheme.specs.values.first) SizedBox(width: wide ? 14 : 7),
              Expanded(child: _Swatch(t, wide)),
            ],
          ],
        );
      },
    ),
  );
}

class _Swatch extends StatelessWidget {
  final ThemeSpec spec;
  final bool wide;
  const _Swatch(this.spec, this.wide);

  @override
  Widget build(BuildContext context) {
    final t = spec;
    final selected = AppTheme.spec.id == t.id;
    final radius = BorderRadius.circular(t.radiusMedium);
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: t.hint,
        child: Material(
          color: t.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: selected ? AppColors.gold : AppColors.border, width: selected ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => AppTheme.select(t.id),
            child: Padding(
              padding: EdgeInsets.all(wide ? 18 : 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (final color in [t.accent, t.green, t.surfaceTop])
                        Container(
                          width: wide ? 14 : 10,
                          height: wide ? 14 : 10,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(t.radiusSmall / 2),
                          ),
                        ),
                      const Spacer(),
                      Icon(
                        selected ? Icons.check_circle : Icons.radio_button_unchecked,
                        color: selected ? t.accent : t.textDim,
                        size: 18,
                      ),
                    ],
                  ),
                  SizedBox(height: wide ? 28 : 16),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      t.name,
                      style: TextStyle(
                        color: t.text,
                        fontFamily: t.displayFont,
                        fontSize: wide ? 26 : 17,
                        fontWeight: t.displayWeight,
                      ),
                    ),
                  ),
                  if (wide)
                    Text(
                      t.hint,
                      style: TextStyle(fontFamily: t.bodyFont, color: t.textDim, fontSize: 13),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Цвета ярких карточек («На вечер», «Итоги года») в текущей теме.
enum FeatureTone { tonight, wrapped, money, trip }

List<Color> featureColors(FeatureTone tone) {
  switch (AppTheme.spec.id) {
    case AppThemeId.bento:
      return switch (tone) {
        FeatureTone.tonight => const [Color(0xFF131418), Color(0xFF131418)],
        FeatureTone.wrapped => const [Color(0xFFCDBBFF), Color(0xFFCDBBFF)],
        FeatureTone.money => const [Color(0xFF2D3BFF), Color(0xFF2D3BFF)],
        FeatureTone.trip => const [Color(0xFFFF6A2B), Color(0xFFFF6A2B)],
      };
    case AppThemeId.glass:
      return const [Color(0x33FFFFFF), Color(0x14FFFFFF)];
    case AppThemeId.paper:
      return const [Color(0xFF15243A), Color(0xFF15243A)];
    case AppThemeId.classic:
      return switch (tone) {
        FeatureTone.wrapped => const [Color(0xFF2A1240), Color(0xFF0E0A18)],
        _ => const [Color(0xFF3A2A08), Color(0xFF171009)],
      };
  }
}

/// Текст поверх такой карточки: тёмный или белый — какой контрастнее.
///
/// Полупрозрачную карточку («Стекло») сначала накладываем на фон темы,
/// иначе белая дымка посчитается белой и текст станет тёмным на тёмном.
Color featureForeground(List<Color> colors) {
  const ink = Color(0xFF111318);
  final base = Color.alphaBlend(colors.first, AppColors.bg);
  double contrast(Color a) {
    final la = a.computeLuminance();
    final lb = base.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  return contrast(ink) > contrast(Colors.white) ? ink : Colors.white;
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Color> colors;
  final VoidCallback onTap;

  const _Feature({required this.icon, required this.title, required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 96),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
            borderRadius: BorderRadius.circular(AppRadius.medium),
            border: AppTheme.spec.isDark ? Border.all(color: AppColors.border) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 27, color: featureForeground(colors)),
              const SizedBox(height: 6),
              Text(title, style: AppText.display(16, color: featureForeground(colors))),
            ],
          ),
        ),
      ),
    );
  }
}
