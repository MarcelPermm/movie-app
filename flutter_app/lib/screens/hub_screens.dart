import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../games/games_screen.dart';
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
  const MoreScreen({super.key, this.onOpen});

  static final _items = [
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
    _MoreItem(Icons.auto_stories_outlined, 'Дневник', 'Настроение, записи и итоги недели', () => sectionRoute(const DiaryScreen())),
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
    final pins = Organizer.pins(Organizer.data);
    final items = _items.where((i) => !pins.contains(i.title)).toList();
    final year = DateTime.now().month == 1 ? DateTime.now().year - 1 : DateTime.now().year;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: _Feature(
                icon: Icons.local_movies_outlined,
                title: 'На вечер',
                colors: featureColors(FeatureTone.tonight),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TonightScreen())),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Feature(
                icon: Icons.auto_awesome_rounded,
                title: 'Итоги $year',
                colors: featureColors(FeatureTone.wrapped),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => WrappedScreen(year: year))),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.tune),
          title: const Text('Главная и меню'),
          subtitle: Text(pins.join(' · ')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => customizeHome(context),
        ),
        if (!pins.contains('Игры'))
          // Игры — крупно: их открывают в дороге одной рукой, искать в списке
          // неудобно.
          _Feature(
            icon: Icons.casino_outlined,
            title: 'Игры · одному или в компании',
            colors: const [Color(0xFF3E8BFF), Color(0xFF8E7CFF)],
            onTap: () {
              if (onOpen != null) {
                onOpen!('Игры');
              } else {
                Navigator.of(context).push(sectionRoute(const GamesScreen()));
              }
            },
          ),
        const SizedBox(height: 16),
        Ink(
          decoration: cardDecoration(),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(items[i].icon, color: AppColors.gold),
                  title: Text(items[i].title, style: TextStyle(color: AppColors.text)),
                  subtitle: Text(items[i].subtitle, style: TextStyle(color: AppColors.textDim, fontSize: 12.5)),
                  trailing: Icon(Icons.chevron_right, color: AppColors.textDim),
                  onTap: () {
                    if (onOpen == null || items[i].title == 'Загрузки') {
                      Navigator.of(context).push(items[i].route());
                    } else {
                      onOpen!(items[i].title == 'Обзор кино' ? 'Обзор' : items[i].title);
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text('ТЕМА', style: kEyebrowStyle),
        const SizedBox(height: 10),
        const ThemePicker(),
      ],
    );
  }
}

/// Выбор темы: карточки с названием, описанием и образцом цветов.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final current = AppTheme.notifier.value;
    return Column(
      children: [
        for (final spec in AppTheme.specs.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              onTap: () => AppTheme.select(spec.id),
              child: Ink(
                padding: const EdgeInsets.all(12),
                decoration: cardDecoration(highlighted: spec.id == current),
                child: Row(
                  children: [
                    // Образец: фон, поверхность и акцент самой темы.
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: spec.bg,
                        borderRadius: BorderRadius.circular(spec.radiusSmall),
                        border: Border.all(color: AppColors.border),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          Expanded(child: ColoredBox(color: spec.text)),
                          const SizedBox(width: 4),
                          Expanded(child: ColoredBox(color: spec.accent)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.name,
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              fontFamily: spec.displayFont,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(spec.hint, style: TextStyle(color: AppColors.textDim, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    if (spec.id == current) Icon(Icons.check_circle, color: AppColors.gold, size: 22),
                  ],
                ),
              ),
            ),
          ),
      ],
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
              Icon(icon, size: 27, color: Colors.white),
              const SizedBox(height: 6),
              Text(title, style: AppText.display(16, color: featureForeground(colors))),
            ],
          ),
        ),
      ),
    );
  }
}
