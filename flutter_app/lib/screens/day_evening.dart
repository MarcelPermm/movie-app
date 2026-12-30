part of 'today_screen.dart';

void _evening(BuildContext context, _TodayData data) async {
  final pick = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final (i, text, icon) in [
            (0, '5 минут · повторить слова', Icons.translate),
            (1, '15 минут · сыграть', Icons.sports_esports_outlined),
            (2, 'Час или больше · выбрать кино', Icons.movie_outlined),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(text),
              onTap: () => Navigator.pop(ctx, i),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (pick == 0) await openQuickReview(context);
  if (pick == 1 && context.mounted) {
    Navigator.push(context, sectionRoute(const GamesScreen()));
  }
  if (pick == 2 && context.mounted) data.openTonight(context);
}
