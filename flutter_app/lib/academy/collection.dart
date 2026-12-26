part of 'academy_screen.dart';

class _Week extends StatelessWidget {
  final Academy a;
  final VoidCallback? onTap;
  final bool compact;
  const _Week({required this.a, this.onTap, this.compact = false});

  @override
  Widget build(BuildContext context) {
    const labels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    final done = a.activity(a.today) > 0;
    final week = a.clock().weekday - 1;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  MonkeyBuddy(happy: done, accessory: a.accessory, size: compact ? 48 : 60),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          done ? 'Цель выполнена' : 'Цель на сегодня',
                          style: AppText.display(17, height: 1.3),
                        ),
                        const SizedBox(height: 3),
                        Text(done ? 'Отличная работа!' : 'Урок или повторение', style: _sub(13)),
                      ],
                    ),
                  ),
                  if (onTap != null) Icon(Icons.chevron_right_rounded, color: AppColors.textDim, size: 20),
                ],
              ),
              if (!compact) ...[
                _gutter,
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (int i = 0; i < 7; i++)
                      Builder(
                        builder: (_) {
                          final active = a.activity(a.today - week + i) > 0;
                          final isToday = week == i;
                          return Expanded(
                            child: Column(
                              children: [
                                Text(
                                  labels[i],
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isToday ? AppColors.gold : AppColors.textDim,
                                    fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Semantics(
                                  label: active ? 'Есть занятие' : 'Нет занятия',
                                  child: AnimatedContainer(
                                    duration: _speed(context),
                                    height: 24,
                                    width: 24,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: active ? AppColors.gold : AppColors.surfaceHigh,
                                      border: isToday && !active
                                          ? Border.all(color: AppColors.gold, width: 1.5)
                                          : null,
                                    ),
                                    child: active
                                        ? Icon(Icons.check_rounded, size: 17, color: AppColors.onGold)
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
              const Divider(height: 29),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 10,
                runSpacing: 7,
                children: [
                  _metric(Icons.local_fire_department_rounded, '${a.streak} дн.', AppColors.red),
                  _metric(Icons.bolt_rounded, '${a.xp} XP', AppColors.gold),
                  _metric(Icons.monetization_on_outlined, '${a.coins}', AppColors.gold),
                ],
              ),
            ],
          ),
          pad: compact ? 14 : 19,
        ),
      ),
    );
  }

  Widget _metric(IconData icon, String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(width: 4),
      Text(label, style: AppText.number(15)),
    ],
  );
}

class _Collection extends StatelessWidget {
  final Academy a;
  const _Collection({required this.a});

  @override
  Widget build(BuildContext context) {
    final scores = [for (int i = 0; i < lessonCount; i++) ?a.score(i)];
    final accuracy = a.attempts == 0 ? '—' : '${(a.hits * 100 / a.attempts).round()}%';
    final stats = _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${a.language.title} · ${a.level.code}', style: AppText.display(21, height: 1.3)),
          _gutter,
          Row(
            children: [
              for (final (amount, label) in [('${a.done} / 60', 'Уроки'), ('${a.cards} / 12', 'Главы')])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(amount, style: AppText.number(25)),
                      Text(label, style: _sub(13)),
                    ],
                  ),
                ),
            ],
          ),
          const Divider(height: 26),
          Text('Все уровни', style: _sub()),
          const SizedBox(height: 6),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [Text('Точность · $accuracy'), Text('Рекорд · ${a.longest} дн.')],
          ),
        ],
      ),
    );
    final awards = [
      (Icons.flight_takeoff_rounded, 'Первый вылет', 'Завершить урок', a.done > 0),
      (Icons.auto_awesome_outlined, 'Без промаха', 'Пройти урок на 100%', scores.contains(100)),
      (Icons.confirmation_num_outlined, 'Билет в кино', 'Пройти главу «Премьера»', a.chapterCount(11) == 5),
      (Icons.local_fire_department_outlined, 'В ритме', 'Заниматься 7 дней подряд', a.longest >= 7),
      (Icons.explore_outlined, 'Весь маршрут', 'Собрать 12 открыток', a.cards == 12),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > 730;
        final width = (box.maxWidth - (wide ? 3 : 1) * 14) / (wide ? 4 : 2);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: stats),
                  const SizedBox(width: 18),
                  Expanded(child: _Week(a: a)),
                ],
              )
            else ...[
              stats,
              _gutter,
              _Week(a: a),
            ],
            const SizedBox(height: 26),
            Text('Аксессуары Monkey', style: AppText.display(22, height: 1.24)),
            const SizedBox(height: 6),
            Text('За новый урок получишь 5 монет, за испытание главы — 10.', style: _sub()),
            _gutter,
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final (i, name) in gearNames.indexed)
                  SizedBox(
                    width: width,
                    child: _panel(
                      Column(
                        children: [
                          MonkeyBuddy(size: 72, happy: i == a.accessory, accessory: i),
                          const SizedBox(height: 8),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              foregroundColor: AppColors.gold,
                            ),
                            onPressed: a.accessory == i || (!a.owned(i) && a.coins < prices[i])
                                ? null
                                : () => _equip(context, i),
                            child: Text(
                              a.accessory == i
                                  ? 'Выбрано'
                                  : a.owned(i)
                                  ? 'Надеть'
                                  : '${prices[i]} монет',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                      pad: 12,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 26),
            Text('Достижения', style: AppText.display(22, height: 1.24)),
            _gutter,
            _panel(
              Column(
                children: [
                  for (final (icon, title, goal, earned) in awards)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(icon, color: earned ? AppColors.gold : AppColors.textDim),
                      title: Text(title),
                      subtitle: Text(goal, style: _sub(13)),
                      trailing: Icon(
                        earned ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
                        color: earned ? AppColors.green : AppColors.textDim,
                        size: 19,
                      ),
                    ),
                ],
              ),
              pad: 14,
            ),
            const SizedBox(height: 26),
            Text('Открытки · ${a.cards} из 12', style: AppText.display(22, height: 1.24)),
            const SizedBox(height: 6),
            Text('Пройди все пять уроков темы и открой её открытку.', style: _sub()),
            _gutter,
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final (i, name) in chapterTitles.indexed)
                  SizedBox(
                    width: width,
                    child: InkWell(
                      onTap: () => _choose(context, a, i),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.small),
                            child: AspectRatio(
                              aspectRatio: 1.8,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ChapterArt(
                                    chapter: i,
                                    spanish: a.language == StudyLanguage.es,
                                    animate: false,
                                  ),
                                  if (a.chapterCount(i) < 5)
                                    ColoredBox(
                                      color: const Color(0xb5171426),
                                      child: Center(
                                        child: Text(
                                          '${a.chapterCount(i)} / 5',
                                          style: AppText.number(17, color: Colors.white),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _equip(BuildContext context, int i) async {
    if (!a.owned(i)) {
      final buy = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.sheet,
          title: Text(gearNames[i]),
          content: Text('Потратить ${prices[i]} игровых монет и надеть аксессуар?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Купить')),
          ],
        ),
      );
      if (buy != true || !context.mounted) return;
    }
    a.wear(i);
  }
}
