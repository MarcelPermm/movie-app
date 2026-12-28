import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/local_store.dart';
import '../theme.dart';
import 'games_common.dart';
import 'daily_logic.dart';

const mint = Color(0xff82ead1), amber = Color(0xffffc873), ink = Color(0xff171d37);
const _tones = [Color(0xff36436a), Color(0xff222a45), amber, mint];

class DailyScreen extends StatefulWidget {
  const DailyScreen({super.key});
  @override
  State<DailyScreen> createState() => _DailyState();
}

class _DailyState extends State<DailyScreen> with WidgetsBindingObserver {
  static const storage = 'games::word-day';
  final keys = FocusNode();
  late int day;
  late DailyRound today;
  DailyRound? practice;
  bool free = false;
  DailyRound get r => free ? practice! : today;
  String? error;
  late Timer wake;
  @override
  void initState() {
    super.initState();
    load();
    LocalStore.progressInstalled.addListener(_installed);
    WidgetsBinding.instance.addObserver(this);
    wake = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  }

  void _installed() {
    if (mounted) setState(load);
  }

  void load() {
    day = dailyId(DateTime.now());
    Map<String, dynamic>? data;
    try {
      data = LocalStore.readMap(storage);
    } on StateError {
      data = null;
    }
    today = DailyRound.today(day, data);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) refresh();
  }

  bool refresh() {
    if (day == dailyId(DateTime.now())) return false;
    setState(() {
      load();
      error = null;
    });
    return true;
  }

  @override
  void dispose() {
    wake.cancel();
    LocalStore.progressInstalled.removeListener(_installed);
    WidgetsBinding.instance.removeObserver(this);
    keys.dispose();
    super.dispose();
  }

  Future<void> save() async {
    try {
      await LocalStore.writeMap(storage, today.export(day), requireSuccess: true);
    } catch (_) {
      if (mounted && !free) setState(() => error = 'Не удалось сохранить ход');
    }
  }

  void random() {
    final pool = dailyWords.keys.where((s) => s != today.answer && s != practice?.answer).toList();
    practice = DailyRound(pool[Random().nextInt(pool.length)]);
  }

  void play(String k) {
    keys.requestFocus();
    if ((refresh() && !free) || r.done) return;
    setState(() {
      error = null;
      if (k == '⌫') {
        if (r.input.isNotEmpty) r.input = r.input.substring(0, r.input.length - 1);
      } else if (k == '?') {
        r.reveal();
      } else if (k == '!') {
        if (!r.submit()) {
          error = r.input.length < 5 ? 'Введите пять букв' : 'Уже проверяли это слово';
          return;
        }
        HapticFeedback.selectionClick();
      } else if (r.input.length < 5 && k.length == 1 && DailyRound.valid(k)) {
        r.input += k;
      } else {
        return;
      }
      if (!free) save();
    });
  }

  KeyEventResult key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      play('⌫');
    } else if (e is KeyRepeatEvent) {
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      play('!');
    } else {
      final c = (e.character ?? key.keyLabel).toUpperCase();
      const en = "QWERTYUIOP[]ASDFGHJKL;'ZXCVBNM,.`";
      if (c.length != 1) return KeyEventResult.ignored;
      final ch = en.contains(c) ? dailyKeys.join()[en.indexOf(c)] : c;
      if (!DailyRound.valid(ch)) return KeyEventResult.ignored;
      play(ch);
    }
    return KeyEventResult.handled;
  }

  Widget text(String s, {double size = 15, Color? color}) => Text(
    s,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: color ?? AppColors.text),
  );
  Widget badge(String title, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, color: color, size: 10),
      const SizedBox(width: 5),
      text(title, size: 13),
    ],
  );
  Widget board() {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Слово дня')),
              ButtonSegment(value: true, label: Text('Тренировка')),
            ],
            selected: {free},
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(selectedBackgroundColor: mint, selectedForegroundColor: ink),
            onSelectionChanged: (v) {
              keys.requestFocus();
              setState(() {
                free = v.first;
                error = null;
                if (free && practice == null) random();
              });
            },
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: text(
            r.done
                ? (r.won ? 'Угадано за ${r.attempts.length} из 6' : 'Ответ — ${r.answer}')
                : '${dailyWords[r.answer]}   ·   Попытка ${r.attempts.length + 1} из 6',
            size: 19,
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          height: 57,
          child: Row(
            children: [
              for (int i = 0; i < 5; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 125),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(17),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: r.done ? [mint, const Color(0xff67bacb)] : const [Color(0xff404f7e), ink],
                      ),
                      border: Border.all(color: i == r.input.length ? amber : Colors.white24, width: 1.5),
                    ),
                    child: text(
                      r.done
                          ? r.answer[i]
                          : i < r.input.length
                          ? r.input[i]
                          : r.known(i)
                          ? r.answer[i]
                          : '·',
                      size: 27,
                      color: r.done
                          ? ink
                          : i < r.input.length
                          ? Colors.white
                          : r.known(i)
                          ? mint
                          : Colors.white38,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              badge('На месте', mint),
              const SizedBox(width: 14),
              badge('В другом месте', amber),
              const SizedBox(width: 14),
              badge('Нет', const Color(0xff7e88a1)),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Expanded(
          child: r.attempts.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: text(
                      'Угадайте слово по теме. Можно проверить любые пять букв. Е и Ё различаются.',
                      color: AppColors.textDim,
                    ),
                  ),
                )
              : ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final entry in r.attempts.indexed.toList().reversed) attempt(entry.$1, entry.$2),
                  ],
                ),
        ),
      ],
    );
  }

  Widget attempt(int index, String word) {
    final marks = checkWord(r.answer, word);
    return TweenAnimationBuilder<double>(
      key: ValueKey((r, index)),
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Transform.translate(offset: Offset(0, (1 - v) * 15), child: child),
      child: Container(
        height: 42,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            for (int i = 0; i < 5; i++)
              Expanded(
                child: Semantics(
                  label: const ['', 'нет', 'есть', 'на месте'][marks[i].index],
                  child: Container(
                    alignment: Alignment.center,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: _tones[marks[i].index],
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: text(
                      word[i],
                      color: marks[i] == MatchKind.absent ? Colors.white70 : ink,
                      size: 19,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget pad() {
    final state = <String, int>{};
    for (final word in r.attempts) {
      final marks = checkWord(r.answer, word);
      for (int i = 0; i < 5; i++) {
        state[word[i]] = max(state[word[i]] ?? 0, marks[i].index);
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (r.done) ...[
          if (!free) text('Завтра будет новое слово', color: AppColors.textDim),
          FilledButton(
            onPressed: () => setState(() {
              free = true;
              random();
              keys.requestFocus();
            }),
            child: Text(free ? 'Ещё слово' : 'В тренировку'),
          ),
        ] else ...[
          SizedBox(
            height: 33,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: text(
                  error ??
                      (r.hint != null
                          ? 'Открыта буква № ${r.hint! + 1}'
                          : r.canHint
                          ? 'Можно открыть одну букву'
                          : 'Подсказка после двух ходов'),
                  color: error == null ? AppColors.textDim : AppColors.red,
                  size: 14,
                ),
              ),
            ),
          ),
          for (final line in dailyKeys)
            Row(
              children: [
                for (final ch in line.split(''))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(1),
                      child: Material(
                        color: _tones[state[ch] ?? 0],
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          onTap: () => play(ch),
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            height: 40,
                            child: Center(
                              child: FittedBox(
                                child: text(
                                  ch,
                                  size: 17,
                                  color: (state[ch] ?? 0) >= 2
                                      ? ink
                                      : state[ch] == 1
                                      ? Colors.white38
                                      : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          Row(
            children: [
              IconButton(
                tooltip: 'Открыть букву',
                onPressed: r.canHint ? () => play('?') : null,
                icon: const Icon(Icons.lightbulb_outline),
              ),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: mint, foregroundColor: ink),
                  onPressed: () => play('!'),
                  child: const FittedBox(child: Text('Проверить')),
                ),
              ),
              IconButton(
                tooltip: 'Стереть',
                onPressed: () => play('⌫'),
                icon: const Icon(Icons.backspace_outlined),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => GameScaffold(
    title: 'Слово дня',
    body: Focus(
      focusNode: keys,
      autofocus: true,
      onKeyEvent: key,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
        child: LayoutBuilder(
          builder: (_, box) {
            final wide = box.maxWidth > 590 && box.maxWidth > box.maxHeight * 1.25;
            final field = box.maxHeight < 280
                ? SingleChildScrollView(child: SizedBox(height: 430, child: board()))
                : board();
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1010 : 560),
                child: wide
                    ? Row(
                        children: [
                          Expanded(child: field),
                          const SizedBox(width: 20),
                          Expanded(child: SingleChildScrollView(child: pad())),
                        ],
                      )
                    : box.maxHeight < 430
                    ? SingleChildScrollView(
                        child: Column(
                          children: [
                            SizedBox(height: 360, child: board()),
                            pad(),
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          Expanded(child: board()),
                          pad(),
                        ],
                      ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
