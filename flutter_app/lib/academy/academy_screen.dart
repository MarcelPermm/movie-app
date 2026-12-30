import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import '../data/trip_repository.dart';
import '../core/config.dart';
import '../screens/player_screen.dart';
import '../learning/lesson.dart' show questions;
import '../models/trip.dart';
import '../theme.dart';
import 'art.dart';
import 'atlas/atlas_panel.dart';
import '../core/life_store.dart';
import 'course.dart';
import 'dialogue.dart';
import 'models.dart';
import 'play.dart';
import 'play_round.dart';
import 'progress.dart';
import 'speech.dart';
import '../adventures/call.dart';
import 'topic_words.dart';

part 'route.dart';
part 'collection.dart';
part 'practice.dart';
part 'travel.dart';
part 'topic_test.dart';

const _amber = Color(0xffffcd7d);
const _night = Color(0xff241931);
const _gutter = SizedBox(height: 16);
const _space = SizedBox(width: 10);
Duration _speed(BuildContext context) => Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 190);
TextStyle _sub([double size = 14]) => TextStyle(fontSize: size, color: AppColors.textDim, height: 1.38);
Widget _panel(Widget child, {double pad = 20}) => Material(
  type: MaterialType.transparency,
  child: Ink(decoration: cardDecoration(), padding: EdgeInsets.all(pad), child: child),
);

Future<void> _launch(BuildContext context, Academy academy, int index, {List<int>? plan}) async {
  while (context.mounted) {
    final i = index;
    final start = academy.draft(i);
    academy.resumeAt(i);
    final next = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PlayScreen(
          language: academy.language,
          level: academy.level,
          index: i,
          accessory: academy.accessory,
          hasNext: () => plan == null ? academy.done < lessonCount : plan.any((n) => academy.score(n) == null),
          onCorrected: academy.corrected,
          chapterDone: () => academy.chapterCount(i ~/ lessonsPerChapter) == lessonsPerChapter,
          startStep: start.step,
          startCorrect: start.correct,
          startMissed: start.missed,
          onStep: (step, correct, missed) => academy.checkpoint(i, step, correct, missed),
          onComplete: (correct, total, missed) => academy.finish(i, correct, total, missed),
        ),
      ),
    );
    if (next != true || academy.done >= lessonCount) break;
    final nextIndex = plan == null ? academy.position : plan.where((n) => academy.score(n) == null).firstOrNull;
    if (nextIndex == null) break;
    index = nextIndex;
  }
}

Future<void> openQuickReview(BuildContext context, {bool fromMovie = false, bool mistakes = false}) async {
  final a = context.read<Academy>();
  final list = fromMovie
      ? a.movieReview
      : mistakes
      ? a.deck.where((e) => e.missed).toList()
      : a.deck;
  if (list.isEmpty) {
    if (!fromMovie && !mistakes) return _launch(context, a, a.position);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(fromMovie ? _Shelf.movie.hint : _Shelf.errors.hint)));
    return;
  }
  await _practice(context, a, list);
}

void openTravelCourse(BuildContext context, Trip trip) {
  _travelPlan(context, context.read<Academy>(), trip);
}

class AcademyToday extends StatelessWidget {
  const AcademyToday({super.key});

  @override
  Widget build(BuildContext context) {
    final a = context.watch<Academy?>();
    if (a == null) return const SizedBox.shrink();
    final done = a.activity(a.today) > 0;
    final due = a.dueCount;
    final movie = due == 0 ? a.movieReview.length : 0;
    final status = due > 0
        ? 'На повторение · $due'
        : done
        ? 'Цель дня выполнена'
        : 'Урок дня · 3–5 мин';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              onTap: due > 0
                  ? () => openQuickReview(context)
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => Scaffold(appBar: AppBar(), body: const AcademyScreen()),
                      ),
                    ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      done ? Icons.check_circle_rounded : Icons.translate_rounded,
                      color: done ? AppColors.green : AppColors.gold,
                      size: 22,
                    ),
                    _space,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${a.language.title} · ${a.level.code}', style: AppText.display(16, height: 1.25)),
                          Text(status, style: _sub(13)),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded, color: AppColors.textDim, size: 19),
                  ],
                ),
              ),
            ),
            if (movie > 0)
              TextButton.icon(
                icon: const Icon(Icons.movie_filter_outlined, size: 18),
                label: Text(
                  'Из кино · $movie ${movie == 1
                      ? 'слово'
                      : movie < 5
                      ? 'слова'
                      : 'слов'}',
                ),
                onPressed: () => openQuickReview(context, fromMovie: true),
              ),
          ],
        ),
      ),
    );
  }
}

class AcademyScreen extends StatefulWidget {
  const AcademyScreen({super.key});
  @override
  State<AcademyScreen> createState() => _AcademyScreenState();
}

class _AcademyScreenState extends State<AcademyScreen> {
  int section = 0;
  _Shelf shelf = _Shelf.all;
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void go(int page, [_Shelf filter = _Shelf.all]) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      section = page;
      shelf = filter;
    });
  }

  Future<void> levels(Academy a) async {
    final result = await showDialog<SkillLevel>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.sheet,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(a.language.title, style: AppText.display(24, height: 1.2))),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Text('Прогресс каждого уровня сохраняется отдельно.', style: _sub()),
                for (final l in SkillLevel.values) ...[
                  _gutter,
                  Material(
                    color: a.level == l ? AppColors.goldWash(.12) : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    child: InkWell(
                      onTap: () => Navigator.pop(ctx, l),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${l.code}  ·  ${l.title}', style: AppText.display(18, height: 1.25)),
                                  const SizedBox(height: 5),
                                  Text(l.description, style: _sub()),
                                  if (a.count(l) > 0)
                                    Text('Пройдено ${a.count(l)} из 60', style: TextStyle(color: AppColors.gold)),
                                ],
                              ),
                            ),
                            _space,
                            Icon(
                              a.level == l ? Icons.check_circle_rounded : Icons.circle_outlined,
                              color: a.level == l ? AppColors.gold : AppColors.textDim,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null && mounted) a.selectLevel(result);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<Academy>();
    final due = a.dueCount;
    final page = switch (section) {
      1 => _Words(a: a, filter: shelf, onSelect: (s) => setState(() => shelf = s)),
      2 => _Collection(a: a),
      _ => _RoutePage(a: a, due: due, go: go),
    };
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final small = box.maxWidth < 680;
          final inset = box.maxWidth < 480
              ? 16.0
              : box.maxWidth > 1180
              ? 40.0
              : 26.0;
          final practice = Wrap(
            spacing: 9,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DialogueScreen(
                      language: a.language,
                      level: a.level,
                      chapter: a.position ~/ lessonsPerChapter,
                      accessory: a.accessory,
                    ),
                  ),
                ),
                icon: const Icon(Icons.forum_outlined, size: 19),
                label: const Text('Диалоги'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CallScreen())),
                icon: const Icon(Icons.phone_in_talk_outlined, size: 18),
                label: const Text('Звонок'),
              ),
            ],
          );
          final controls = Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.medium),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final lang in StudyLanguage.values)
                        Semantics(
                          selected: a.language == lang,
                          label: lang.title,
                          excludeSemantics: true,
                          button: true,
                          onTap: () => a.selectLanguage(lang),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.small),
                            onTap: () => a.selectLanguage(lang),
                            child: AnimatedContainer(
                              duration: _speed(context),
                              curve: Curves.easeOutCubic,
                              padding: EdgeInsets.symmetric(horizontal: small ? 13 : 17, vertical: 9),
                              decoration: BoxDecoration(
                                color: a.language == lang ? AppColors.gold : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppRadius.small),
                              ),
                              child: Text(
                                box.maxWidth < 520 ? lang.name.toUpperCase() : lang.title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: a.language == lang ? AppColors.onGold : AppColors.textDim,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: () => levels(a),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                  foregroundColor: AppColors.text,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      box.maxWidth < 400 ? a.level.code : '${a.level.code} · ${a.level.title}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  ],
                ),
              ),
            ],
          );
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1390),
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(inset, small ? 10 : 28, inset, 46),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: small ? 6 : 20,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            Text('Языки', style: AppText.display(small ? 29 : 38, height: 1.2)),
                            if (!small) practice,
                          ],
                        ),
                        controls,
                      ],
                    ),
                    SizedBox(height: small ? 4 : 12),
                    if (AppTheme.spec.id == AppThemeId.paper) Divider(color: AppColors.text, thickness: 1.5),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: AppColors.border)),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final (i, text) in const [
                              (0, 'Курс'),
                              (3, 'Все темы'),
                              (4, 'Рассказы'),
                              (1, 'Словарь'),
                              (2, 'Прогресс'),
                            ])
                              Padding(
                                padding: EdgeInsets.only(right: small ? 16 : 28),
                                child: Semantics(
                                  selected: (section == 5 ? 3 : section) == i,
                                  child: InkWell(
                                    onTap: () => go(i),
                                    child: AnimatedContainer(
                                      duration: _speed(context),
                                      curve: Curves.easeOutCubic,
                                      decoration: BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            color: i == (section == 5 ? 3 : section)
                                                ? AppColors.gold
                                                : Colors.transparent,
                                            width: 3,
                                          ),
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(vertical: 13),
                                      child: Row(
                                        children: [
                                          if (!small) ...[
                                            Icon(
                                              const [
                                                Icons.route_outlined,
                                                Icons.book_outlined,
                                                Icons.insights_outlined,
                                                Icons.grid_view_rounded,
                                                Icons.auto_stories_outlined,
                                              ][i],
                                              color: i == (section == 5 ? 3 : section)
                                                  ? AppColors.gold
                                                  : AppColors.textDim,
                                              size: 17,
                                            ),
                                            const SizedBox(width: 7),
                                          ],
                                          Text(
                                            text,
                                            style: TextStyle(
                                              color: i == (section == 5 ? 3 : section)
                                                  ? AppColors.gold
                                                  : AppColors.textDim,
                                              fontWeight: FontWeight.w600,
                                              fontSize: small ? 15 : 16,
                                            ),
                                          ),
                                          if (i == 1 && due > 0) ...[
                                            const SizedBox(width: 5),
                                            Badge(
                                              label: Text('$due'),
                                              backgroundColor: AppColors.gold,
                                              textColor: AppColors.onGold,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: small ? 12 : 22),
                    if (a.failed)
                      ListTile(
                        title: const Text('Не удалось сохранить изменения'),
                        trailing: TextButton(onPressed: a.retry, child: const Text('Повторить')),
                      ),
                    AnimatedSwitcher(
                      duration: _speed(context),
                      switchInCurve: Curves.easeOutCubic,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          for (final old in previous)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: ClipRect(
                                  child: OverflowBox(
                                    alignment: Alignment.topCenter,
                                    maxHeight: double.infinity,
                                    child: old,
                                  ),
                                ),
                              ),
                            ),
                          ?current,
                        ],
                      ),
                      child: AtlasPanel(
                        key: ValueKey((LifeStore.user, a.language, a.level, section)),
                        language: a.language,
                        level: a.level.index,
                        section: section,
                        onTab: go,
                        onLevels: () => levels(a),
                        legacy: page,
                        practice: small ? practice : null,
                        prioritizeLegacy: shelf != _Shelf.all,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
