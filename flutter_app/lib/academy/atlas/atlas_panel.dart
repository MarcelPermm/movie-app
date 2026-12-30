import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../models.dart';
import 'atlas_files.dart';
import 'atlas_lessons.dart';
import 'atlas_scene.dart';
import 'atlas_state.dart';
import 'lessons_speech.dart';
import 'library.dart';

part 'atlas_dictionary.dart';

const _gap = SizedBox(height: 16);
const _thin = SizedBox(height: 8);
TextStyle _dim([double size = 13]) =>
    TextStyle(fontSize: size, color: AppColors.textDim, height: 1.45);
TextStyle _label([double size = 16]) => TextStyle(
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: AppColors.text,
  height: 1.25,
);
Widget _heading(String title, [Widget? action]) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 10),
  child: Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 10,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(title, style: AppText.display(22, height: 1.35)),
      ?action,
    ],
  ),
);
Widget _stack(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: children,
);
void _message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String _when(AtlasState state, String date) {
  if (date.isEmpty) return '';
  if (date == state.day(1)) return 'завтра';
  if (date.compareTo(state.day()) <= 0) return 'сегодня';
  return '${date.substring(8)}.${date.substring(5, 7)}';
}

Future<bool> _ask(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class AtlasPanel extends StatefulWidget {
  const AtlasPanel({
    super.key,
    required this.language,
    required this.level,
    required this.section,
    required this.onTab,
    required this.onLevels,
    required this.legacy,
    this.practice,
    required this.prioritizeLegacy,
  });
  final StudyLanguage language;
  final int level, section;
  final ValueChanged<int> onTab;
  final VoidCallback onLevels;
  final Widget legacy;
  final Widget? practice;
  final bool prioritizeLegacy;
  @override
  State<AtlasPanel> createState() => _AtlasPanelState();
}

class _AtlasPanelState extends State<AtlasPanel> {
  late final AtlasState s = AtlasState(widget.language.name, widget.level);
  final legacy = GlobalKey();
  int? topic;
  String query = '', grade = 'Любой';
  @override
  void initState() {
    super.initState();
    s.addListener(refresh);
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.dispose();
    super.dispose();
  }

  Future<void> pickGoal() async {
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Цель на день'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            child: Text(
              'Потренируй столько разных слов за день. Повторы одного слова считаются один раз. У каждого языка своя цель.',
              style: _dim(15),
            ),
          ),
          for (final n in [3, 6, 12, 18])
            ListTile(
              title: Text('$n ${n == 3 ? 'слова' : 'слов'}'),
              trailing: s.goal == n
                  ? Icon(Icons.check_circle, color: AppColors.gold)
                  : null,
              onTap: () => Navigator.pop(ctx, n),
            ),
        ],
      ),
    );
    if (mounted && value != null) s.setGoal(value);
  }

  void review() {
    final due = s.review;
    if (due.isNotEmpty) {
      openAtlasLesson(context, s, due, 'Повторение');
      return;
    }
    final next =
        s.words.map((w) => s.dueDate(w.id)).where((d) => d.isNotEmpty).toList()
          ..sort();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          next.isEmpty
              ? 'Как повторять слова'
              : 'Следующий повтор — ${_when(s, next.first)}',
        ),
        content: const Text(
          'Сохрани слово в закладки или потренируй его. После верного ответа оно вернётся через день, потом через 3, 7, 14, 30, 60 и 90 дней. Ошибки останутся в очереди на сегодня.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onTab(1);
            },
            child: const Text('Открыть словарь'),
          ),
        ],
      ),
    );
  }

  void details(int n) {
    if (widget.section != 3) {
      s.selectTopic(n);
      widget.onTab(3);
      return;
    }
    setState(() => topic = n);
    s.selectTopic(n);
    _top();
  }

  void _top() {
    final c = Scrollable.maybeOf(context);
    if (c != null && c.position.hasContentDimensions) c.position.jumpTo(0);
  }

  Future<void> study(int n) async {
    s.selectTopic(n);
    final words = s.topicWords(n);
    final pending = words.where((w) => !s.known(w.id)).toList();
    await openAtlasLesson(
      context,
      s,
      pending.isEmpty ? words : pending,
      atlasTopics[n],
    );
  }

  Future<void> transfer(bool upload) async {
    try {
      if (upload) {
        final raw = await readAtlasFile();
        if (raw == null || !mounted || !s.active) return;
        final data = AtlasBackup.parse(raw);
        final ok = await _ask(
          context,
          'Загрузить копию?',
          'Своих слов в файле · ${data.customCount}. Отметок по словам · ${data.recordCount}. Текущие наборы, словарь тем, повторы и чтение обоих языков будут заменены на всех устройствах этого аккаунта. Старые уроки и слова плеера останутся на месте.',
          'Заменить',
        );
        if (!ok || !mounted || !s.active) return;
        await s.restore(data);
        if (mounted) {
          _message(
            context,
            s.failed ? 'Не удалось сохранить данные' : 'Копия загружена',
          );
        }
      } else {
        await saveAtlasFile(s.toBackup());
      }
    } on AtlasFileCancelled {
      return;
    } on FormatException catch (e) {
      if (mounted) _message(context, e.message);
    } catch (_) {
      if (mounted) _message(context, 'Не удалось открыть или сохранить файл.');
    }
  }

  Future<void> backup() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Копия курса'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 4, 22, 12),
            child: Text(
              'В JSON входят слова, наборы, цели, расписание повторов и прогресс чтения обоих языков. Можно перенести их из макета V6. Данные уроков и плеера синхронизируются отдельно.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: const Text('Сохранить копию'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file_rounded),
            title: const Text('Загрузить из JSON'),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (result != null && mounted && s.active) await transfer(result);
  }

  @override
  Widget build(BuildContext context) {
    final classic = KeyedSubtree(key: legacy, child: widget.legacy);
    return _stack([
      if (s.failed)
        ListTile(
          title: const Text('Не удалось сохранить прогресс'),
          trailing: TextButton(
            onPressed: s.retry,
            child: const Text('Повторить'),
          ),
        ),
      switch (widget.section) {
        1 => _stack([
          if (widget.prioritizeLegacy) ...[classic, _gap],
          _Dictionary(
            state: s,
            onBackup: backup,
            onClassic: widget.prioritizeLegacy
                ? null
                : () {
                    final target = legacy.currentContext;
                    if (target != null) Scrollable.ensureVisible(target);
                  },
          ),
          if (!widget.prioritizeLegacy) ...[
            _gap,
            const Divider(),
            _gap,
            classic,
          ],
        ]),
        2 => _stack([summary(true), _gap, classic]),
        3 => topic == null ? topics() : detail(topic!),
        4 => stories(),
        5 => detail(s.focus),
        _ => _stack([home(), _gap, classic]),
      },
    ]);
  }

  Widget home() {
    final n = s.focus;
    final books = [
      if (s.lastRead != null) s.lastRead!,
      for (int i = 0; i < atlasTopics.length; i++)
        if (i != s.lastRead &&
            atlasStory(s.lang, i).level == atlasLevels[s.level])
          i,
    ];
    return _stack([
      LayoutBuilder(
        builder: (ctx, b) => b.maxWidth < 800
            ? _stack([hero(n), _thin, summary(false)])
            : Row(
                children: [
                  Expanded(child: hero(n)),
                  const SizedBox(width: 18),
                  SizedBox(width: 296, child: summary(true)),
                ],
              ),
      ),
      if (widget.practice != null) ...[_gap, widget.practice!],
      _thin,
      _heading(
        'Выбери тему',
        TextButton.icon(
          onPressed: () => widget.onTab(3),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Все 12'),
        ),
      ),
      LayoutBuilder(
        builder: (ctx, b) {
          final width =
              (b.maxWidth < 540 ? b.maxWidth * .46 : (b.maxWidth - 48) / 5)
                  .clamp(128.0, 270.0);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 1; i <= 5; i++)
                  Padding(
                    padding: EdgeInsets.only(right: i < 5 ? 12 : 0),
                    child: SizedBox(
                      width: width,
                      child: tile((n + i) % atlasTopics.length),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      _thin,
      _heading(
        'Читаем вместе',
        TextButton.icon(
          onPressed: () => widget.onTab(4),
          icon: const Icon(Icons.auto_stories_outlined),
          label: const Text('Все рассказы'),
        ),
      ),
      LayoutBuilder(
        builder: (ctx, b) => _grid(
          b.maxWidth,
          b.maxWidth < 580 ? 1 : 3,
          books.take(b.maxWidth < 580 ? 1 : 3).map(book).toList(),
        ),
      ),
      const SizedBox(height: 22),
      _heading(
        'Уроки и практика',
        TextButton.icon(
          onPressed: backup,
          icon: const Icon(Icons.sync_alt_rounded),
          label: const Text('Копия курса'),
        ),
      ),
    ]);
  }

  Widget hero(int n) {
    const prompts = [
      'Купить билет и не пропустить пересадку',
      'Сделать заказ и попросить счёт',
      'Спросить дорогу и найти нужное место',
      'Договориться о встрече и поделиться новостями',
      'Обсудить проект с коллегами',
      'Обменяться впечатлениями после сеанса',
      'Рассказать о месте, где живёшь',
      'Выбрать маршрут на выходные',
      'Сравнить цены и решить, что купить',
      'Рассказать, что тебя волнует',
      'Позвать друга на тренировку',
      'Обсудить любимые песни и концерт',
    ];
    final count = s.topicWords(n).where((w) => s.known(w.id)).length;
    final next = List.generate(
      atlasTopics.length,
      (j) => (j + n + 1) % atlasTopics.length,
    ).where((i) => s.topicWords(i).any((w) => !s.known(w.id))).firstOrNull;
    final complete = count == 6;
    return LayoutBuilder(
      builder: (ctx, b) {
        final wide = b.maxWidth >= 610;
        return ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.large),
          child: Stack(
            children: [
              Positioned.fill(child: AtlasScene(n, key: ValueKey(n))),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x08031123),
                        Color(0x5508182a),
                        Color(0xf8081422),
                      ],
                      stops: [0, .41, .94],
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: b.maxWidth,
                  minHeight: wide ? 370 : 260,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 34 : 16,
                    wide ? 112 : 89,
                    wide ? 34 : 16,
                    wide ? 28 : 18,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'ТЕМА ${(n + 1).toString().padLeft(2, '0')} ИЗ 12    ·    ${atlasLevels[s.level]}',
                        style: const TextStyle(
                          letterSpacing: 1.1,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      _thin,
                      Text(
                        atlasTopics[n],
                        style: AppText.display(
                          wide ? 54 : 30,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      _thin,
                      Text(
                        prompts[n],
                        style: TextStyle(
                          fontSize: wide ? 17 : 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      _gap,
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gold,
                              foregroundColor: AppColors.onGold,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: () =>
                                study(complete && next != null ? next : n),
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 20,
                            ),
                            label: Text(
                              complete
                                  ? (next == null ? 'Ещё раз' : 'Дальше')
                                  : count == 0
                                  ? 'Учить слова'
                                  : 'Продолжить',
                            ),
                          ),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              minimumSize: const Size(0, 48),
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70),
                            ),
                            onPressed: () {
                              s.selectTopic(n);
                              widget.onTab(5);
                            },
                            child: Text(count == 0 ? '6 слов' : '$count из 6'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget summary(bool week) {
    final count = s.todayCount, goal = s.goal, due = s.review.length;
    final days = List.generate(7, (i) => s.count(i - 6)), now = s.clock();
    final goalView = InkWell(
      onTap: pickGoal,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (count / goal).clamp(0, 1)),
              duration: Duration(
                milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 470,
              ),
              builder: (ctx, value, _) => SizedBox.square(
                dimension: week ? 46 : 30,
                child: CircularProgressIndicator(
                  value: value,
                  backgroundColor: AppColors.border,
                  color: AppColors.gold,
                  strokeWidth: 3,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _stack([
                Text('Цель дня', style: _dim()),
                Text('$count из $goal', style: _label(week ? 22 : 17)),
              ]),
            ),
            if (week)
              Icon(Icons.edit_outlined, size: 18, color: AppColors.textDim),
          ],
        ),
      ),
    );
    final repeat = InkWell(
      onTap: review,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: _stack([
          Text('Повторение · $due', style: _label(week ? 16 : 13)),
          Text(
            due > 0 ? 'Потренировать' : 'Как это работает',
            style: _dim(week ? 14 : 12),
          ),
        ]),
      ),
    );
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: Padding(
        padding: EdgeInsets.all(week ? 20 : 12),
        child: week
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 330),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    goalView,
                    _gap,
                    Text(
                      'За неделю · ${days.fold<int>(0, (a, b) => a + b)}',
                      style: _dim(),
                    ),
                    _gap,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final (i, total) in days.indexed)
                          Expanded(
                            child: Column(
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: CircleAvatar(
                                    radius: 15,
                                    backgroundColor: total > 0
                                        ? AppColors.goldWash(.2)
                                        : AppColors.surfaceHigh,
                                    child: Text(
                                      total > 0 ? '$total' : '·',
                                      style: _label(13),
                                    ),
                                  ),
                                ),
                                _thin,
                                Text(
                                  const [
                                    'Пн',
                                    'Вт',
                                    'Ср',
                                    'Чт',
                                    'Пт',
                                    'Сб',
                                    'Вс',
                                  ][(now.weekday + i) % 7],
                                  style: _dim(12),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    _gap,
                    const Divider(),
                    repeat,
                  ],
                ),
              )
            : Row(
                children: [
                  Expanded(child: goalView),
                  const SizedBox(width: 10),
                  Expanded(child: repeat),
                ],
              ),
      ),
    );
  }

  Widget tile(int n) {
    final count = s.topicWords(n).where((w) => s.known(w.id)).length;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      onTap: () {
        if (widget.section == 3) {
          details(n);
        } else {
          s.selectTopic(n);
          widget.onTab(5);
        }
      },
      child: _stack([
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: AspectRatio(aspectRatio: 2, child: AtlasScene(n)),
        ),
        _thin,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(atlasTopics[n], style: _label(15))),
            Text('$count / 6', style: _dim(12)),
          ],
        ),
        _thin,
        LinearProgressIndicator(
          value: count / 6,
          color: AppColors.gold,
          backgroundColor: AppColors.border,
          borderRadius: BorderRadius.circular(4),
        ),
      ]),
    );
  }

  Widget _grid(double width, int columns, List<Widget> items) {
    final gap = width > 750 ? 18.0 : 12.0;
    return Wrap(
      spacing: gap,
      runSpacing: 20,
      children: [
        for (final item in items)
          SizedBox(
            width: (width - gap * (columns - 1)) / columns - .02,
            child: item,
          ),
      ],
    );
  }

  Widget topics() {
    final match = atlasNormalize(query);
    final list = [
      for (int i = 0; i < atlasTopics.length; i++)
        if (atlasNormalize(atlasTopics[i]).contains(match) ||
            s
                .topicWords(i, allLevels: true)
                .any(
                  (w) =>
                      atlasNormalize('${w.term} ${w.meaning}').contains(match),
                ))
          tile(i),
    ];
    return _stack([
      _heading(
        'Темы по уровню',
        TextButton.icon(
          onPressed: widget.onLevels,
          icon: const Icon(Icons.tune),
          label: Text(atlasLevels[s.level]),
        ),
      ),
      TextField(
        maxLength: 80,
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          counterText: '',
          hintText: 'Найти тему или слово',
        ),
        onChanged: (v) => setState(() => query = v),
      ),
      _gap,
      if (list.isEmpty) const Text('Совпадений нет. Попробуй другое слово.'),
      LayoutBuilder(
        builder: (ctx, b) => _grid(
          b.maxWidth,
          b.maxWidth > 960
              ? 4
              : b.maxWidth > 550
              ? 3
              : 2,
          list,
        ),
      ),
    ]);
  }

  Widget detail(int n) => _stack([
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () {
          if (widget.section == 5) {
            widget.onTab(3);
          } else {
            setState(() => topic = null);
            _top();
          }
        },
        icon: const Icon(Icons.arrow_back),
        label: const Text('Ко всем темам'),
      ),
    ),
    ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: SizedBox(height: 185, child: AtlasScene(n)),
    ),
    _heading(
      atlasTopics[n],
      TextButton.icon(
        onPressed: widget.onLevels,
        icon: const Icon(Icons.tune),
        label: Text(atlasLevels[s.level]),
      ),
    ),
    Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => study(n),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Тренировка'),
        ),
        OutlinedButton.icon(
          onPressed: () => openAtlasStory(context, s, n),
          icon: const Icon(Icons.auto_stories_outlined),
          label: const Text('Рассказ'),
        ),
      ],
    ),
    _gap,
    for (final w in s.topicWords(n)) _WordRow(state: s, word: w),
    _gap,
    Text('Закладки появятся в словаре и в очереди повторений.', style: _dim()),
  ]);
  Widget book(int n) {
    final story = atlasStory(s.lang, n);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openAtlasStory(context, s, n),
        child: _stack([
          Stack(
            children: [
              AspectRatio(aspectRatio: 2, child: AtlasScene(n)),
              Positioned(
                right: 10,
                top: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xc80d1428),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      story.level,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(13),
            child: _stack([
              Text(
                s.done(n)
                    ? 'Прочитано'
                    : s.position(n) > 0
                    ? '${math.min(6, s.position(n) + 1)} из 6'
                    : '${atlasTopics[n]} · 2 мин',
                style: _dim(12),
              ),
              _thin,
              Text(story.title, style: _label(17)),
              _thin,
              Text(story.ru, style: _dim(14)),
              _gap,
              LinearProgressIndicator(
                value: s.done(n) ? 1 : s.position(n) / 6,
                color: AppColors.gold,
                backgroundColor: AppColors.border,
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget stories() => _stack([
    _heading(
      'Рассказы по уровню',
      DropdownButton<String>(
        value: grade,
        items: [
          for (final g in ['Любой', ...atlasLevels])
            DropdownMenuItem(value: g, child: Text(g)),
        ],
        onChanged: (g) => setState(() => grade = g!),
      ),
    ),
    _thin,
    LayoutBuilder(
      builder: (ctx, b) => _grid(
        b.maxWidth,
        b.maxWidth > 1060
            ? 4
            : b.maxWidth > 645
            ? 3
            : 2,
        [
          for (int i = 0; i < atlasTopics.length; i++)
            if (grade == 'Любой' || atlasStory(s.lang, i).level == grade)
              book(i),
        ],
      ),
    ),
  ]);
}
