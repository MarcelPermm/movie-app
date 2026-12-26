part of 'academy_screen.dart';

// Two scenes a topic. IDs point to the same lessons and rewards as the main course.
const _itinerary = [0, 1, 5, 6, 20, 21, 10, 11, 15, 16, 35, 36, 40, 41];

Future<void> _travelPlan(BuildContext context, Academy a, Trip? trip) async {
  final spanish = RegExp(
    r'испан|барселон|мадрид|валенси|мексик|аргентин|перу\b|чили\b|малага|севиль|barcelona|madrid|spain|mexico',
    caseSensitive: false,
  ).hasMatch(trip?.name ?? '');
  final choice = await showDialog<(StudyLanguage, int)>(
    context: context,
    builder: (_) => _TravelPlan(a: a, trip: trip, spanish: spanish),
  );
  if (choice == null || !context.mounted) return;
  a.selectLanguage(choice.$1);
  await _launch(context, a, choice.$2, plan: _itinerary);
}

class _TravelPlan extends StatefulWidget {
  final Academy a;
  final Trip? trip;
  final bool spanish;
  const _TravelPlan({required this.a, required this.trip, required this.spanish});
  @override
  State<_TravelPlan> createState() => _TravelPlanState();
}

class _TravelPlanState extends State<_TravelPlan> {
  late StudyLanguage lang = widget.spanish ? StudyLanguage.es : widget.a.language;
  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final level = a.levelOf(lang);
    final items = course(lang, level);
    bool finished(int i) => a.completed(lang, level, i);
    final next = _itinerary.where((i) => !finished(i)).firstOrNull;
    final count = _itinerary.where(finished).length;
    final trip = widget.trip;
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: AppColors.sheet,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 570),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trip?.name ?? 'В дорогу',
                      style: AppText.display(24, height: 1.2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Закрыть',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                '${trip == null ? 'План на две недели' : trip.dateLabel}  ·  $count из 14 уроков',
                style: _sub(),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final l in StudyLanguage.values)
                    ChoiceChip(
                      label: Text('${l.title} · ${a.levelOf(l).code}'),
                      selected: lang == l,
                      selectedColor: AppColors.goldWash(.16),
                      checkmarkColor: AppColors.gold,
                      side: BorderSide(color: lang == l ? AppColors.gold : AppColors.border),
                      onSelected: (_) => setState(() => lang = l),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (day, i) in _itinerary.indexed)
                      ListTile(
                        onTap: () => Navigator.pop(context, (lang, i)),
                        contentPadding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                        title: Text(
                          'День ${day + 1}  ·  ${chapterTitles[i ~/ 5]}',
                          style: TextStyle(
                            color: i == next ? AppColors.gold : AppColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(items[i].ru, style: _sub()),
                        trailing: Icon(
                          finished(i) ? Icons.check_circle_rounded : Icons.play_arrow_rounded,
                          color: finished(i) ? AppColors.green : AppColors.gold,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, (lang, next ?? _itinerary.first)),
                  child: Text(
                    next == null
                        ? 'Повторить'
                        : count == 0
                        ? 'Начать подготовку'
                        : 'Продолжить',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
