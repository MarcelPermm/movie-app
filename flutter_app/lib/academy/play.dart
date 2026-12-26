import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/planner.dart';
import 'art.dart';
import 'course.dart';
import 'models.dart';
import 'play_round.dart';
import 'speech.dart';

part 'play_exercise.dart';

class PlayScreen extends StatefulWidget {
  final StudyLanguage language;
  final SkillLevel level;
  final int index;
  final Future<int> Function(int correct, int total, Set<int> missed) onComplete;
  final int accessory;
  final int startStep;
  final int startCorrect;
  final Set<int> startMissed;
  final void Function(int step, int correct, Set<int> missed) onStep;

  /// Вычисляем после сохранения, так как уроки доступны в любом порядке.
  final bool Function()? hasNext;
  final bool Function()? chapterDone;
  final ValueChanged<int>? onCorrected;

  const PlayScreen({
    super.key,
    required this.language,
    required this.level,
    required this.index,
    required this.onComplete,
    required this.accessory,
    required this.startStep,
    required this.startCorrect,
    required this.startMissed,
    required this.onStep,
    this.hasNext,
    this.chapterDone,
    this.onCorrected,
  });

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  late final _lines = course(widget.language, widget.level);
  late final _lesson = lessonTurns(_lines, widget.index);
  late final _missed = {...widget.startMissed};
  late int _step = widget.startStep.clamp(0, _lesson.length - 1);
  late int _correct = widget.startCorrect.clamp(0, _step);
  int _combo = 0;
  int? _xp;
  bool _saving = false;
  bool _saveError = false;
  bool _summary = false;
  List<AcademyTurn>? _review;
  final _retry = <int>{};
  final _scroll = ScrollController();
  List<AcademyTurn> get _turns => _review ?? _lesson;
  bool get _last => _step == _turns.length - 1;
  int get _chapter => widget.index ~/ lessonsPerChapter;
  bool get _boss => (widget.index + 1) % lessonsPerChapter == 0;

  @override
  void dispose() {
    _scroll.dispose();
    unawaited(stopSpeech());
    super.dispose();
  }

  void _answer(Set<int> errors) {
    setState(() {
      _combo = errors.isEmpty ? _combo + 1 : 0;
      if (_review != null) {
        _retry.addAll(errors);
      } else {
        if (errors.isEmpty) _correct++;
        _missed.addAll(errors);
      }
    });
    if (_review != null) {
      if (errors.isEmpty) widget.onCorrected?.call(_turns[_step].row);
      return;
    }
    if (_last) {
      unawaited(_complete());
    } else {
      widget.onStep(_step + 1, _correct, Set.of(_missed));
    }
  }

  Future<void> _complete() async {
    if (_saving || _xp != null) return;
    setState(() {
      _saving = true;
      _saveError = false;
    });
    try {
      final xp = await widget.onComplete(_correct, _lesson.length, Set.of(_missed));
      if (mounted) {
        setState(() {
          _xp = xp;
          _retry.addAll(_missed);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _saveError = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _advance() {
    if (_saving) return;
    if (_saveError) {
      unawaited(_complete());
      return;
    }
    unawaited(stopSpeech());
    _scroll.jumpTo(0);
    setState(() {
      if (_last) {
        _summary = true;
      } else {
        _step++;
      }
    });
  }

  // Повторяем только те реплики, которые вызвали трудности. Награда
  // и результат основной попытки не пересчитываются при повторении.
  void _repeat() {
    _scroll.jumpTo(0);
    setState(() {
      final rng = Random();
      _review = [for (final i in _retry) makeTurn(_lines, i, Exercise.gap, rng)];
      _step = 0;
      _combo = 0;
      _retry.clear();
      _summary = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _review != null && !_summary
        ? 'Работа над ошибками'
        : '${chapterTitles[_chapter]} · ${widget.level.code}';
    final motion = !MediaQuery.disableAnimationsOf(context);
    final turn = _turns[_step];
    final wide = MediaQuery.sizeOf(context).width >= 840;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1050),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16),
                child: Column(
                  children: [
                    if (MediaQuery.sizeOf(context).height > 420) SizedBox(height: wide ? 22 : 8),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Завершить занятие',
                          onPressed: _saving ? null : () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                        Expanded(
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _summary ? '✓' : '${_step + 1} / ${_turns.length}',
                          style: AppText.number(16, color: AppColors.gold),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < _turns.length; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: Duration(milliseconds: motion ? 200 : 0),
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: _summary || i < _step
                                    ? AppColors.green
                                    : i == _step
                                    ? AppColors.gold
                                    : AppColors.surfaceHigh,
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: EdgeInsets.fromLTRB(0, wide ? 36 : 20, 0, 26),
                        child: _summary
                            ? _results()
                            : _PlayExercise(
                                key: ValueKey((_review != null, _step)),
                                lines: _lines,
                                turn: turn,
                                language: widget.language,
                                accessory: widget.accessory,
                                caption: _review != null
                                    ? 'Повторение'
                                    : _boss
                                    ? 'Финал главы'
                                    : 'Урок ${widget.index + 1}',
                                typing: _review != null || widget.index.isOdd,
                                combo: _combo,
                                motion: motion,
                                wide: wide,
                                onAnswer: _answer,
                                onAdvance: _saving ? null : _advance,
                                nextText: _saving
                                    ? 'Сохраняем…'
                                    : _saveError
                                    ? 'Сохранить ещё раз'
                                    : _last
                                    ? 'К результатам'
                                    : 'Дальше',
                                saveError: _saveError,
                              ),
                      ),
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

  String get _resultTitle {
    if (_review != null && _retry.isEmpty) return 'Ошибки разобраны!';
    if (widget.chapterDone?.call() == true) return 'Глава пройдена!';
    return _boss ? 'Испытание пройдено!' : 'Урок завершён!';
  }

  Widget _results() {
    final next = widget.hasNext?.call() ?? widget.index + 1 < _lines.length;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: PlannerPanel(
          accent: AppColors.green,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: MonkeyBuddy(size: 110, happy: true, accessory: widget.accessory)),
              const SizedBox(height: 14),
              Text(_resultTitle, textAlign: TextAlign.center, style: AppText.display(30, height: 1.15)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _score('Верно с первого раза', '$_correct / ${_lesson.length}', AppColors.green),
                  ),
                  Expanded(child: _score('Опыт за урок', '+$_xp XP', AppColors.gold)),
                ],
              ),
              if ((_xp ?? 0) > 0) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.monetization_on_outlined, color: AppColors.gold, size: 19),
                    const SizedBox(width: 6),
                    Text(
                      _boss ? '+10 монет' : '+5 монет',
                      style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              if (_retry.isNotEmpty) ...[
                Text('Ещё разок', style: AppText.display(20)),
                for (final index in _retry)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${_lines[index].word} — ${_lines[index].meaning}',
                      style: TextStyle(color: AppColors.text),
                    ),
                  ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _repeat,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Повторить ошибки'),
                ),
                const SizedBox(height: 8),
              ],
              if (next)
                FilledButton.icon(
                  key: const ValueKey('academy-next-lesson'),
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Следующий урок'),
                ),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('К курсу')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _score(String label, String value, Color color) => Column(
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value, style: AppText.number(26, color: color)),
      ),
      const SizedBox(height: 6),
      Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textDim, fontSize: 13),
      ),
    ],
  );
}
