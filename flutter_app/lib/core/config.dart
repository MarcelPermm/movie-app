/// Единая точка настройки бэкенда.
///
/// Тот же сервер, что использует веб-версия (frontend/config.js).
/// Переопределяется при сборке:
///   flutter run --dart-define=API_BASE_URL=http://localhost:8000
class Config {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://movie-app-xwuo.onrender.com',
  );

  /// Картинки TMDB — через наш сервер (/img на бэкенде): у части
  /// провайдеров image.tmdb.org не открывается, и вместо постеров были
  /// пустые карточки. Размеры те же, что у TMDB.
  static const String tmdbCard = '$apiBaseUrl/img/w342';
  static const String tmdbPoster = '$apiBaseUrl/img/w500';
  static const String tmdbBackdrop = '$apiBaseUrl/img/w1280';
  static const String tmdbStill = '$apiBaseUrl/img/w300';
  static const String tmdbProfile = '$apiBaseUrl/img/w185';
  static const String tmdbLogo = '$apiBaseUrl/img/w154';

  /// Как часто фоновая синхронизация освежает данные сама по себе.
  /// Всё, что свежее этого срока, читается из локального кэша без похода в сеть.
  static const Duration syncInterval = Duration(minutes: 30);

  /// Таймаут одного сетевого запроса. Render может просыпаться из сна,
  /// поэтому запас щедрый — но UI на него не смотрит, он уже отрисован из кэша.
  static const Duration requestTimeout = Duration(seconds: 60);

  /// Источники плеера.
  ///
  /// The providers handle audio and caption selection inside their own players.
  /// Keep older keys for users resuming an existing show.
  static const originalSources = {
    'vidsrc_sh': 'VidSrc · .sh',
    '2embed': '2Embed',
    'vidlink': 'VidLink',
    'vidsrc': 'VidSrc · .to',
    'vidfast': 'VidFast',
  };

  static const watchSources = {
    ...originalSources,
    'vsembed': 'VidSrc · vsembed.su',
    'videasy': 'Videasy',
    'videasy_to': 'Videasy · .to',
    'vidking': 'Vidking',
  };

  static const defaultWatchSource = 'vidsrc_sh';

  /// Quick switching cycles through the tested providers. Keep every other
  /// source in the menu, including legacy keys saved with a series.
  static String nextWatchSource(String current) => switch (current) {
    'vidsrc_sh' => '2embed',
    '2embed' => 'vidlink',
    _ => defaultWatchSource,
  };

  /// Ссылка на плеер конкретной серии или фильма.
  static String embedUrl(String source, String mediaType, int tmdbId, {int season = 1, int episode = 1}) {
    final isTv = mediaType == 'tv';
    final path = isTv ? 'tv/$tmdbId/$season/$episode' : 'movie/$tmdbId';
    switch (source) {
      case 'vidfast':
        return 'https://vidfast.vc/$path?autoPlay=false';
      case 'videasy':
        return isTv
            ? 'https://player.videasy.net/tv/$tmdbId/$season/$episode'
            : 'https://player.videasy.net/movie/$tmdbId';
      case '2embed':
        return isTv
            ? 'https://www.2embed.cc/embedtv/$tmdbId&s=$season&e=$episode'
            : 'https://www.2embed.cc/embed/$tmdbId';
      case 'vsembed':
        return isTv
            ? 'https://vsembed.su/embed/tv/$tmdbId/$season/$episode'
            : 'https://vsembed.su/embed/movie/$tmdbId';
      case 'videasy_to':
        return isTv
            ? 'https://player.videasy.to/tv/$tmdbId/$season/$episode?overlay=true'
            : 'https://player.videasy.to/movie/$tmdbId?overlay=true';
      case 'vidking':
        return isTv
            ? 'https://www.vidking.net/embed/tv/$tmdbId/$season/$episode?autoPlay=true'
            : 'https://www.vidking.net/embed/movie/$tmdbId?autoPlay=true';
      case 'vidsrc':
        return 'https://vidsrc.to/embed/$path';
      case 'vidlink':
        return 'https://vidlink.pro/$path?autoplay=false';
      case 'vidsrc_sh':
      default:
        return 'https://vidsrc.sh/embed/$path';
    }
  }

  /// Встраиваемый плеер YouTube — для iframe на странице-обёртке.
  static String youtubeEmbedUrl(String key) => 'https://www.youtube.com/embed/$key?autoplay=1&rel=0';

  static String youtubeUrl(String key) => 'https://www.youtube.com/watch?v=$key';
}
