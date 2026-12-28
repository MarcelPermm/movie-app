part of 'academy_screen.dart';

class _RoutePage extends StatelessWidget {
  final Academy a;
  final int due;
  final void Function(int, [_Shelf]) go;
  const _RoutePage({required this.a, required this.due, required this.go});

  @override
  Widget build(BuildContext context) {
    final trip = context.watch<TripRepository?>()?.upcoming.where((t) => t.eventType != 'event').firstOrNull;
    final film = a.movieReview;
    final mistakes = a.deck.where((item) => item.missed).length;
    final title = film.firstOrNull?.term.scene?.source;
    final practice = [
      (
        Icons.history_rounded,
        'Повторение',
        due > 0 ? 'Сегодня · ${math.min(5, due)}' : 'До 5 слов',
        () => a.deck.isEmpty ? go(1, _Shelf.all) : openQuickReview(context),
      ),
      (
        Icons.movie_filter_outlined,
        'Из кино',
        film.isEmpty ? 'Из субтитров' : 'Слов · ${film.length}',
        () => film.isEmpty ? go(1, _Shelf.movie) : openQuickReview(context, fromMovie: true),
      ),
      (
        Icons.auto_fix_high_rounded,
        'Мои ошибки',
        mistakes > 0 ? 'Повторить · $mistakes' : 'Нет ошибок',
        () => mistakes == 0 ? go(1, _Shelf.errors) : openQuickReview(context, mistakes: true),
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 948;
        final rail = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Week(a: a, onTap: () => go(2)),
            _gutter,
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Практика', style: AppText.display(21, height: 1.3)),
                  const SizedBox(height: 8),
                  for (final (i, entry) in practice.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    _link(
                      entry.$1,
                      entry.$2,
                      i == 1 && title != null ? '$title · ${film.length}' : entry.$3,
                      entry.$4,
                    ),
                  ],
                ],
              ),
            ),
            _gutter,
            _panel(_travelLink(context, trip), pad: 16),
          ],
        );
        final main = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Hero(a: a),
            if (!wide) ...[
              const SizedBox(height: 12),
              _panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (box.maxWidth < 316 || MediaQuery.textScalerOf(context).scale(13) > 15)
                      for (final entry in practice) _link(entry.$1, entry.$2, entry.$3, entry.$4)
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final entry in practice)
                            Expanded(
                              child: InkWell(
                                onTap: entry.$4,
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
                                  child: Column(
                                    children: [
                                      Icon(entry.$1, color: AppColors.gold, size: 22),
                                      const SizedBox(height: 7),
                                      Text(
                                        entry.$2,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.text,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(entry.$3, textAlign: TextAlign.center, style: _sub(12)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    if (title != null) ...[
                      const Divider(height: 1),
                      TextButton.icon(
                        onPressed: () => openQuickReview(context, fromMovie: true),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text('$title · ${film.length}', maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ],
                ),
                pad: 8,
              ),
              _gutter,
              _Week(a: a, onTap: () => go(2), compact: true),
            ],
            const SizedBox(height: 25),
            Row(
              children: [
                Expanded(child: Text('Темы', style: AppText.display(24, height: 1.25))),
                Text('${a.done} из $lessonCount уроков', style: _sub()),
              ],
            ),
            _gutter,
            _topics(context),
            if (!wide) ...[_gutter, _panel(_travelLink(context, trip), pad: 16)],
          ],
        );
        return wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: main),
                  const SizedBox(width: 24),
                  SizedBox(width: box.maxWidth > 1120 ? 314 : 278, child: rail),
                ],
              )
            : main;
      },
    );
  }

  Widget _travelLink(BuildContext context, Trip? trip) => _link(
    Icons.airplane_ticket_outlined,
    trip == null ? 'В дорогу' : 'К поездке',
    trip == null ? 'План на 14 дней' : '${trip.name} · ${trip.dateLabel}',
    () => _travelPlan(context, a, trip),
  );

  Widget _link(IconData icon, String title, String description, VoidCallback onTap) => ListTile(
    contentPadding: EdgeInsets.zero,
    horizontalTitleGap: 10,
    minLeadingWidth: 20,
    onTap: onTap,
    leading: Icon(icon, color: AppColors.gold, size: 23),
    title: Text(
      title,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text),
    ),
    subtitle: Text(description, style: _sub(13)),
    trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textDim, size: 19),
  );

  Widget _topics(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final cols = box.maxWidth >= 616 ? 2 : 1;
      final width = (box.maxWidth - (cols - 1) * 14) / cols;
      return Wrap(
        spacing: 14,
        runSpacing: 12,
        children: [
          for (final (i, title) in chapterTitles.indexed)
            SizedBox(width: width, child: _topic(context, i, title)),
        ],
      );
    },
  );

  Widget _topic(BuildContext context, int i, String title) {
    final num = a.chapterCount(i);
    final active = i == a.position ~/ 5 && a.done < lessonCount;
    final radius = BorderRadius.circular(AppRadius.medium);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: cardDecoration(highlighted: active),
        child: InkWell(
          borderRadius: radius,
          onTap: () => _choose(context, a, i),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: SizedBox(
                    width: 80,
                    height: 66,
                    child: ChapterArt(chapter: i, spanish: a.language == StudyLanguage.es, animate: false),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.display(16.5, height: 1.3)),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 9,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (int j = 0; j < 5; j++)
                                Container(
                                  width: 12,
                                  height: 5,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(3),
                                    color: a.score(i * 5 + j) != null
                                        ? AppColors.green
                                        : AppColors.textDim.withValues(alpha: .22),
                                  ),
                                ),
                            ],
                          ),
                          Text('$num / 5', style: _sub(12)),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  num == 5 ? Icons.verified_rounded : Icons.chevron_right_rounded,
                  color: num == 5
                      ? AppColors.green
                      : active
                      ? AppColors.gold
                      : AppColors.textDim,
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final Academy a;
  const _Hero({required this.a});
  @override
  Widget build(BuildContext context) {
    final index = a.position;
    final i = index ~/ 5;
    final step = a.draft(index).step;
    final chapter = chapterScenes[i];
    final isBoss = index % 5 == 4;
    final action = step > 0
        ? 'Продолжить'
        : a.score(index) != null
        ? 'Пройти ещё раз'
        : isBoss
        ? 'К испытанию'
        : 'Начать урок';
    return LayoutBuilder(
      builder: (context, box) {
        final small = box.maxWidth < 500;
        return ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.large),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Positioned.fill(
                child: ChapterArt(chapter: i, spanish: a.language == StudyLanguage.es),
              ),
              if (small)
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0xe315102a), Color(0x1415102a)]),
                    ),
                  ),
                ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: small ? 201 : 246),
                child: Padding(
                  padding: EdgeInsets.all(small ? 19 : 30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'ГЛАВА ${i + 1}   /   ${isBoss ? 'ИСПЫТАНИЕ' : 'УРОК ${index % 5 + 1} ИЗ 5'}',
                        style: kEyebrowStyle.copyWith(
                          color: _amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth * (small ? .82 : .56)),
                        child: Text(
                          chapter,
                          style: AppText.display(small ? 28 : 37, color: Colors.white, height: 1.15),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        step > 0 ? 'Выполнено $step из 8 заданий' : '8 заданий   ·   3–5 мин',
                        style: const TextStyle(color: Color(0xffe7dff0), fontSize: 14),
                      ),
                      const SizedBox(height: 22),
                      FilledButton.icon(
                        onPressed: () => _launch(context, a, index),
                        style: FilledButton.styleFrom(
                          backgroundColor: _amber,
                          foregroundColor: _night,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: Icon(isBoss ? Icons.emoji_events_rounded : Icons.play_arrow_rounded, size: 22),
                        label: Text(
                          action,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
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
}

Future<void> _choose(BuildContext context, Academy a, int ch) async {
  final tested = a.testResults(ch).length;
  final lines = course(a.language, a.level);
  final index = await showDialog<int>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.sheet,
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  SizedBox(
                    height: 142,
                    child: ChapterArt(chapter: ch, spanish: a.language == StudyLanguage.es, animate: false),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xcc171129), Color(0x22171129)]),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 54, 16),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ГЛАВА ${ch + 1}   /   ${a.level.code}',
                              style: kEyebrowStyle.copyWith(color: _amber),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              chapterTitles[ch],
                              style: AppText.display(24, color: Colors.white, height: 1.2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton.filled(
                      tooltip: 'Назад',
                      onPressed: () => Navigator.pop(ctx),
                      style: IconButton.styleFrom(backgroundColor: _night, foregroundColor: Colors.white),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Icon(Icons.style_outlined, color: AppColors.gold),
                title: const Text('Тест на 100 слов'),
                subtitle: Text(
                  tested == 0 ? '${a.level.code} · 10 подходов по 10 слов' : 'Готово $tested из 100',
                  style: _sub(13),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(ctx, -1),
              ),
              const Divider(height: 1),
              for (int j = ch * 5; j < ch * 5 + 5; j++)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.goldWash(.12),
                    foregroundColor: AppColors.gold,
                    child: a.score(j) != null
                        ? const Icon(Icons.done_rounded)
                        : j % 5 == 4
                        ? const Icon(Icons.emoji_events_outlined, size: 20)
                        : Text('${j % 5 + 1}'),
                  ),
                  title: Text(
                    j % 5 == 4 ? 'Испытание главы' : lines[j].ru,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.text),
                  ),
                  subtitle: j % 5 == 4 || a.score(j) != null || a.draft(j).step > 0
                      ? Text(
                          a.draft(j).step > 0
                              ? 'Продолжить · ${a.draft(j).step} из 8'
                              : a.score(j) != null
                              ? 'Лучший результат · ${a.score(j)}%'
                              : 'Все пять диалогов',
                          style: _sub(13),
                        )
                      : null,
                  trailing: Icon(Icons.play_arrow_rounded, color: AppColors.gold),
                  onTap: () => Navigator.pop(ctx, j),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    ),
  );
  if (!context.mounted || index == null) return;
  if (index == -1) {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _TopicTest(a: a, chapter: ch),
      ),
    );
  } else {
    await _launch(context, a, index);
  }
}
