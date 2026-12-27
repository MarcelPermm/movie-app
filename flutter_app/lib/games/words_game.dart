import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'game_artwork.dart';
import 'games_common.dart';
import 'logic.dart';
import 'words_ru.dart';

enum _Stage { handOver, playing, paused, review }

class WordsScreen extends StatefulWidget {
  final int teams;
  const WordsScreen({super.key, required this.teams});

  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _seconds = 60, _turn = 0;
  bool _penalty = true;
  var _stage = _Stage.handOver;
  WordsMatch _newMatch() => WordsMatch(words: wordsRu, teams: widget.teams, skipPenalty: _penalty);
  late WordsMatch _match = _newMatch();
  late final _timer = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _stage == _Stage.playing) {
        HapticFeedback.heavyImpact();
        setState(() => _stage = _Stage.review);
      }
    });
  String get _team => teamNames[_match.team];
  String get _points => '${_match.roundScore >= 0 ? '+' : ''}${_match.roundScore}';
  Color get _color => playerColors[_match.team];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _stage == _Stage.playing) _pause();
  }

  void _restart() {
    _timer.reset();
    setState(() {
      _turn = 0;
      _match = _newMatch();
      _stage = _Stage.handOver;
    });
  }

  void _play() {
    final fresh = _stage == _Stage.handOver;
    if (!fresh && _stage != _Stage.paused) return;
    if (fresh) {
      if (_turn == 0 && _match.skipPenalty != _penalty) _match = _newMatch();
      _timer.duration = Duration(seconds: _seconds);
      _timer.reset();
    }
    setState(() => _stage = _Stage.playing);
    _timer.forward();
  }

  void _pause() {
    _timer.stop();
    setState(() => _stage = _Stage.paused);
  }

  void _answer(bool yes) {
    if (_stage != _Stage.playing) return;
    HapticFeedback.selectionClick();
    setState(yes ? _match.guessed : _match.skipped);
  }

  void _finish() {
    setState(() {
      _match.finishRound();
      _turn++;
      _stage = _Stage.handOver;
    });
    final w = _match.winner;
    if (w >= 0) {
      showResult(
        context,
        title: 'Победили ${teamNames[w]}!',
        color: playerColors[w],
        subtitle: _match.scores.join('   ·   '),
        onAgain: _restart,
      );
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.space && _stage != _Stage.review) {
      if (_stage == _Stage.playing) {
        _pause();
      } else {
        _play();
      }
    } else if (_stage == _Stage.playing &&
        (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) {
      _answer(k == LogicalKeyboardKey.arrowRight);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _key,
    child: GameScaffold(
      title: 'Объясни слово',
      onRestart: _stage == _Stage.playing ? null : _restart,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            children: [
              ScoreRow(scores: _match.scores, active: _match.team, names: teamNames),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: switch (_stage) {
                    _Stage.handOver => _handover(),
                    _Stage.playing => _playing(),
                    _Stage.paused => Center(
                      child: FilledButton.icon(
                        onPressed: _play,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Продолжить'),
                      ),
                    ),
                    _Stage.review => _review(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _handover() => LayoutBuilder(
    builder: (ctx, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: (box.maxHeight * .26).clamp(75, 175),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: const GameArtwork(Cover.words),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '$_team · раунд ${1 + _turn ~/ widget.teams}',
              textAlign: TextAlign.center,
              style: AppText.display(24, color: _color, height: 1.2),
            ),
            const SizedBox(height: 7),
            Text(
              'Передайте экран ведущему. Объясняйте без однокоренных слов. Цель — ${_match.target} очков.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.35, color: AppColors.textDim),
            ),
            const SizedBox(height: 16),
            if (_turn == 0) ...[
              SegmentedButton<int>(
                segments: [
                  for (final s in [30, 60, 90]) ButtonSegment(value: s, label: Text('$s с')),
                ],
                showSelectedIcon: false,
                selected: {_seconds},
                onSelectionChanged: (s) => setState(() => _seconds = s.first),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('−1 за пропуск'),
                value: _penalty,
                onChanged: (v) => setState(() => _penalty = v),
              ),
            ],
            FilledButton.icon(
              onPressed: _play,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Начать · $_seconds с'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _playing() {
    final prev = _match.roundLog.lastOrNull;
    final disabled = MediaQuery.disableAnimationsOf(context);
    Widget action(bool yes, String text) => Expanded(
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          backgroundColor: yes ? const Color(0xFF48E5B4) : AppColors.surfaceHigh,
          foregroundColor: yes ? const Color(0xFF052B26) : AppColors.text,
        ),
        onPressed: () => _answer(yes),
        child: FittedBox(
          child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
      ),
    );
    double travel = 0;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: AnimatedBuilder(
                animation: _timer,
                builder: (ctx, _) {
                  final left = ((1 - _timer.value) * _seconds).ceil();
                  final color = left <= 5 ? playerColors.first : AppColors.gold;
                  return Row(
                    children: [
                      Text(formatSeconds(left), style: AppText.number(21, color: color)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: 1 - _timer.value,
                          borderRadius: BorderRadius.circular(5),
                          color: color,
                          minHeight: 7,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(width: 14),
            Text(_points, style: AppText.number(21)),
            IconButton(onPressed: _pause, tooltip: 'Пауза', icon: const Icon(Icons.pause_rounded)),
          ],
        ),
        Expanded(
          child: GestureDetector(
            onHorizontalDragStart: (_) => travel = 0,
            onHorizontalDragUpdate: (d) => travel += d.delta.dx,
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (travel.abs() > 52 || v.abs() > 420) _answer(travel.abs() > 52 ? travel > 0 : v > 0);
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(25),
              child: AnimatedSwitcher(
                duration: disabled ? Duration.zero : const Duration(milliseconds: 180),
                layoutBuilder: (current, old) => Stack(fit: StackFit.expand, children: [...old, ?current]),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: Tween(begin: .94, end: 1.0).animate(a),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: DecoratedBox(
                  key: ValueKey(_match.roundLog.length),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color.lerp(_color, const Color(0xFF362269), .44)!, const Color(0xFF18183D)],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _match.current,
                        style: AppText.display(56, height: 1.2, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Text(
            prev == null
                ? 'Смахни карточку или нажми стрелку'
                : '${prev.$1}  ${prev.$2
                      ? '+1'
                      : _penalty
                      ? '−1'
                      : '0'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textDim),
          ),
        ),
        Row(children: [action(false, '← Пропуск'), const SizedBox(width: 10), action(true, 'Угадали →')]),
      ],
    );
  }

  Widget _review() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('$_team  $_points', style: AppText.display(24, color: _color, height: 1.2)),
      const SizedBox(height: 6),
      Text(
        _match.roundLog.isEmpty ? 'Время вышло' : 'Нажми на слово, чтобы исправить результат.',
        style: TextStyle(color: AppColors.textDim),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: _match.roundLog.length,
          itemBuilder: (_, i) {
            final (word, ok) = _match.roundLog[i];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(word),
              leading: Icon(
                ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: ok ? playerColors[2] : playerColors.first,
              ),
              trailing: Text(
                ok
                    ? '+1'
                    : _penalty
                    ? '−1'
                    : '0',
              ),
              onTap: () => setState(() => _match.toggle(i)),
            );
          },
        ),
      ),
      FilledButton(onPressed: _finish, child: const Text('Завершить ход')),
    ],
  );
}
