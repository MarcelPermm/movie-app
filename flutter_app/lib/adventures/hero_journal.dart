import 'package:flutter/material.dart';
import '../core/organizer.dart';
import '../theme.dart';
import 'stage.dart';
import 'story_store.dart';
import 'rpg_station.dart';

enum RadioSkill {
  care('Дисциплина', 'Инженер', Icons.settings_input_antenna_rounded),
  speech('Языки', 'Корреспондент', Icons.record_voice_over_outlined),
  memory('Память', 'Архивист', Icons.inventory_2_outlined);

  const RadioSkill(this.label, this.job, this.icon);
  final String label, job;
  final IconData icon;
  static RadioSkill of(RadioFact f) => switch (f.source) {
    RadioSource.task => care,
    RadioSource.lesson => speech,
    _ => memory,
  };
}

class RadioHero {
  RadioHero(RadioStation station, Map<String, dynamic> data) {
    for (final turn in station.turns) {
      _earned[turn.fact.token] = turn.fact;
    }
    final claims = data[key];
    if (claims is Map) {
      for (final k in claims.keys) {
        final fact = RadioFact.parse(k);
        if (fact != null && claims[k] == true) _earned[fact.token] = fact;
      }
    }
  }
  // Independent action keys allow the regular account merge to unite claims
  // from two devices without incrementing XP for the same event twice.
  static const key = 'radio-journey-v1';
  final _earned = <String, RadioFact>{};
  int get xp => 10 * _earned.length;
  int get level => xp ~/ 50 + 1;
  int rank(RadioSkill skill) => _earned.values.where((f) => RadioSkill.of(f) == skill).length;
  RadioSkill? get profession {
    final best = RadioSkill.values.reduce((a, b) => rank(a) >= rank(b) ? a : b);
    return RadioSkill.values.any((s) => s != best && rank(s) == rank(best)) ? null : best;
  }

  String get job => profession?.job ?? 'Универсал';
  bool canClaim(RadioFact fact) =>
      !_earned.containsKey(fact.token) &&
      RadioFact.parse(fact.token) != null &&
      (fact.source != RadioSource.note || !_earned.values.any((f) => f.source == RadioSource.note));
  Map<String, bool> including(RadioFact fact) => {
    for (final k in _earned.keys) k: true,
    if (canClaim(fact)) fact.token: true,
  };
  String get broadcast => switch (level) {
    1 => 'Микрофон снова работает. На втором уровне сигнал дойдёт до соседнего дома.',
    2 => 'В доме напротив зажёгся свет. Из приёмника шепчут «Я узнала голос отца. У вас сохранилась запись?»',
    3 => 'В монтажной нашлась подписанная катушка. На ней тот самый голос учит девочку называть созвездия.',
    _ => switch (profession) {
      null => 'Ты собрал команду из трёх районов. Каждую неделю ведущим становится один из слушателей.',
      RadioSkill.care => 'Ты ставишь антенну на крыше. Теперь каждую пятницу дети во дворе ловят звёздные уроки.',
      RadioSkill.speech => 'Ты ведёшь ночной эфир на двух языках. Впервые слушатели отвечают с другого берега океана.',
      RadioSkill.memory =>
        'Ты открываешь фонотеку. Девочка с записи, теперь уже бабушка, приносит письмо для следующего эфира.',
    },
  };
}

class HeroJournal extends StatefulWidget {
  const HeroJournal({super.key, required this.station});
  final RadioStation station;
  @override
  State<HeroJournal> createState() => _HeroJournalState();
}

class _HeroJournalState extends State<HeroJournal> {
  final owner = StoryStore.owner;
  RadioArchive? archive;
  String? message;
  bool saving = false;
  int shown = 3;

  Future<void> review(RadioFact fact) async {
    final title = archive?.reveal(fact);
    if (title == null || owner != StoryStore.owner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('${fact.source.label} · +10 опыта'),
        content: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Назад')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Засчитать')),
        ],
      ),
    );
    if (mounted && ok == true) await earn(fact);
  }

  Future<void> earn(RadioFact fact) async {
    if (owner == null || owner != StoryStore.owner || saving) return;
    final hero = RadioHero(widget.station, Organizer.data);
    final fresh = RadioArchive(owner);
    if (!hero.canClaim(fact) || !fresh.facts.any((f) => f.token == fact.token)) {
      setState(() {
        archive = fresh;
        message = 'Дело уже учтено или его статус изменился.';
      });
      return;
    }
    setState(() => saving = true);
    try {
      await Organizer.set(RadioHero.key, hero.including(fact));
      if (!mounted || StoryStore.owner != owner) return;
      final upgraded = RadioHero(widget.station, Organizer.data);
      setState(() {
        message = upgraded.level > hero.level
            ? 'Новый уровень · ${upgraded.level}'
            : '+10 опыта · ${RadioSkill.of(fact).label}';
        archive = fresh;
      });
    } on Object {
      if (mounted) setState(() => message = 'Не удалось записать опыт. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.station.finished || owner == null || owner != StoryStore.owner) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Organizer.watch,
      builder: (_, child) {
        if (owner != StoryStore.owner) return const SizedBox.shrink();
        final hero = RadioHero(widget.station, Organizer.data);
        final next = archive?.facts.where(hero.canClaim).toList() ?? const <RadioFact>[];
        return StoryPanel(
          tint: Adventure.rpg.tint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('ПАСПОРТ ГЕРОЯ', style: kEyebrowStyle),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(hero.profession?.icon ?? Icons.auto_awesome_rounded, color: AppColors.gold),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${hero.job} · ур. ${hero.level}', style: AppText.display(20, height: 1.2))),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: hero.xp % 50 / 50,
                minHeight: 7,
                borderRadius: BorderRadius.circular(5),
                color: AppColors.gold,
              ),
              const SizedBox(height: 6),
              Text('${hero.xp} опыта · до уровня ${hero.level + 1} ещё ${50 - hero.xp % 50}'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  for (final s in RadioSkill.values)
                    Text('${s.label}  ${hero.rank(s)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
              const Divider(height: 27),
              Text(hero.broadcast, style: const TextStyle(height: 1.45)),
              const SizedBox(height: 10),
              Text(
                'За каждое дело +10 опыта один раз. Три дела из эфира уже учтены. Профессию определяет ведущий навык. При равенстве ты универсал.',
                style: TextStyle(fontSize: 13, color: AppColors.textDim, height: 1.4),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.radar_rounded),
                label: Text(archive == null ? 'Проверить дела' : 'Обновить список'),
                onPressed: saving
                    ? null
                    : () => setState(() {
                        archive = RadioArchive(owner);
                        shown = 3;
                        message = null;
                      }),
              ),
              if (message != null)
                Semantics(
                  liveRegion: true,
                  child: Text(message!, style: TextStyle(color: AppColors.gold)),
                ),
              if (archive != null && next.isEmpty)
                const Text('Пока всё учтено. Пройди новый урок или закрой задачу, затем обнови список.'),
              for (final fact in next.take(shown))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: StoryChoice(
                    icon: RadioSkill.of(fact).icon,
                    label: '${fact.source.label} · +10',
                    detail: [if (fact.caption.isNotEmpty) fact.caption, 'Показать на устройстве'].join(' · '),
                    onTap: saving ? null : () => review(fact),
                  ),
                ),
              if (next.length > shown)
                TextButton(onPressed: () => setState(() => shown += 5), child: const Text('Ещё дела')),
            ],
          ),
        );
      },
    );
  }
}
