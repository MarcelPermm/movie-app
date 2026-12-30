import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../data/series_repository.dart';
import '../models/series.dart';
import '../theme.dart';
import '../widgets/net_image.dart';
import 'movie_detail_screen.dart';
import 'player_screen.dart';

Future<void> continueEpisode(BuildContext context, TvProgress progress) async {
  final repo = context.read<SeriesRepository>();
  final user = repo.session.userId;
  void remember(int season, int episode, String source) {
    if (!context.mounted || user != repo.session.userId) return;
    repo.recordOpen(
      showId: progress.showId,
      title: progress.title,
      posterPath: progress.posterPath,
      backdropPath: progress.backdropPath,
      season: season,
      episode: episode,
      source: source,
    );
  }

  final source = Config.watchSources.containsKey(progress.source)
      ? progress.source!
      : Config.defaultWatchSource;
  if (!PlayerScreen.isSupported) {
    final url = Config.embedUrl(
      source,
      'tv',
      progress.showId,
      season: progress.season,
      episode: progress.episode,
    );
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      remember(progress.season, progress.episode, source);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Не удалось открыть плеер')));
    }
    return;
  }
  remember(progress.season, progress.episode, source);
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(
        tmdbId: progress.showId,
        mediaType: 'tv',
        title: progress.title,
        source: source,
        season: progress.season,
        episode: progress.episode,
        movie: progress.asMovie,
        onPlaybackChanged: remember,
      ),
    ),
  );
}

/// One-tap continuation of the most recent episode, also used on Today.
class ContinueWatchingCard extends StatelessWidget {
  const ContinueWatchingCard({super.key});
  @override
  Widget build(BuildContext context) {
    final episode = context.watch<SeriesRepository?>()?.progress.firstOrNull;
    if (episode == null) return const SizedBox.shrink();
    final image = episode.stillUrl ?? episode.asMovie.posterUrl;
    return Material(
      color: AppColors.surfaceHigh,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => continueEpisode(context, episode),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.medium),
                child: SizedBox(
                  width: MediaQuery.sizeOf(context).width > 720 ? 132 : 74,
                  height: 80,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (image != null)
                        NetImage(
                          imageUrl: image,
                          aspect: episode.stillUrl == null ? 2 / 3 : 16 / 9,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                      const ColoredBox(color: Color(0x44000000)),
                      Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: AppColors.gold, shape: BoxShape.circle),
                          child: Padding(
                            padding: const EdgeInsets.all(7),
                            child: Icon(Icons.play_arrow_rounded, color: AppColors.onGold, size: 22),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Продолжить · ${episode.code}',
                      style: TextStyle(color: AppColors.gold, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      episode.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.display(18, height: 1.25),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'О сериале',
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => MovieDetailScreen(movie: episode.asMovie))),
                icon: Icon(Icons.info_outline_rounded, color: AppColors.textDim),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
