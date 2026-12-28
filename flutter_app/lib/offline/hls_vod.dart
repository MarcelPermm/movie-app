part of 'library.dart';

const _unsupportedHls = FormatException(
  'Нужна завершённая запись M3U8 в формате fMP4 с одной дорожкой видео со звуком. Эфиры, отдельное аудио и защищённые потоки не поддерживаются.',
);

/// A small subset of RFC 8216: public same-origin VOD, one init section,
/// independent ISO BMFF files, no byte ranges, sidecar audio, keys or live edge.
/// Also validates a selected public site's playlist before offline conversion.
extension _HlsVod on MovieTransfer {
  Future<Uint8List> _part(Uri url, int maxBytes) async {
    final (length, body) = await _open(url.toString(), directOnly: true);
    final data = BytesBuilder(copy: false);
    await for (final chunk in body) {
      _check();
      if (data.length + chunk.length > maxBytes) throw const FormatException('Слишком большой фрагмент HLS.');
      data.add(chunk);
    }
    if (length != null && length != data.length) {
      throw const FormatException('Фрагмент загрузился не полностью.');
    }
    return data.takeBytes();
  }

  Uri _resolvePart(Uri base, String path) {
    final next = fileLink(base.resolve(path).toString());
    if (path.isEmpty || next.origin != base.origin || next == base) throw _unsupportedHls;
    return next;
  }

  Future<List<String>> _playlist(Uri url) async {
    final bytes = await _part(url, 1500000);
    final lines = const LineSplitter()
        .convert(utf8.decode(bytes))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.firstOrNull != '#EXTM3U' ||
        lines.any(
          (s) =>
              RegExp(
                r'^#EXT-X-(?:SESSION-KEY|KEY|BYTERANGE|DISCONTINUITY|GAP|I-FRAMES-ONLY|PART|SKIP|DEFINE|PRELOAD-HINT)\b',
              ).hasMatch(s) ||
              (s.startsWith('#EXT-X-MEDIA:') && s.contains('TYPE=AUDIO') && s.contains('URI=')),
        )) {
      throw _unsupportedHls;
    }
    return lines;
  }

  /// A truncated/error response must never be appended as another fragment.
  void _checkBoxes(Uint8List bytes, {required bool init}) {
    final view = ByteData.sublistView(bytes);
    var start = 0, header = false, body = false;
    while (start < bytes.length) {
      if (bytes.length - start < 8) throw _unsupportedHls;
      final size = view.getUint32(start);
      final type = ascii.decode(bytes.sublist(start + 4, start + 8), allowInvalid: true);
      if (size < 8 || size > bytes.length - start) throw _unsupportedHls;
      if (type == (init ? 'ftyp' : 'moof')) header = true;
      if (header && size > 8 && type == (init ? 'moov' : 'mdat')) body = true;
      start += size;
    }
    if (!body) throw _unsupportedHls;
  }

  Stream<List<int>> _hlsVideo(Uri url, {int? expectedMinutes}) async* {
    var lines = await _playlist(url);
    final variants = <int, Uri>{};
    for (final (index, line) in lines.indexed) {
      if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;
      final height = int.tryParse(RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(line)?[1] ?? '');
      if (height == null || index + 1 >= lines.length || lines[index + 1].startsWith('#')) continue;
      if (line.contains('AUDIO=') || line.contains('VIDEO=')) continue;
      variants[height] = _resolvePart(url, lines[index + 1]);
    }
    if (variants.isNotEmpty) {
      final heights = variants.keys.toList()..sort();
      final selected = heights.where((h) => h <= 720).lastOrNull ?? heights.first;
      url = variants[selected]!;
      lines = await _playlist(url);
    }
    if (lines.last != '#EXT-X-ENDLIST') throw _unsupportedHls;
    final parts = <Uri>[];
    var seconds = 0.0;
    var durationPending = false;
    for (final line in lines) {
      if (line.startsWith('#EXT-X-MAP:')) {
        final path = RegExp(r'^#EXT-X-MAP:URI="([^"]+)"$').firstMatch(line)?[1];
        if (path == null || parts.isNotEmpty || durationPending) throw _unsupportedHls;
        parts.add(_resolvePart(url, path));
      } else if (line.startsWith('#EXTINF:')) {
        final duration = double.tryParse(line.substring(8).split(',').first);
        if (parts.isEmpty || durationPending || duration == null || !duration.isFinite || duration <= 0) {
          throw _unsupportedHls;
        }
        seconds += duration;
        durationPending = true;
      } else if (!line.startsWith('#')) {
        if (!durationPending || parts.length > 12000) throw _unsupportedHls;
        parts.add(_resolvePart(url, line));
        durationPending = false;
      }
    }
    if (parts.length < 2 || durationPending) throw _unsupportedHls;
    final expected = (expectedMinutes ?? 0) * 60;
    if (expected > 0 && (seconds - expected).abs() > expected * .18 + 35) {
      throw const FormatException('Длительность потока не совпадает с карточкой. Попробуйте другой вариант.');
    }
    for (final (index, part) in parts.indexed) {
      final data = await _part(part, index == 0 ? 4 * 1024 * 1024 : 32 * 1024 * 1024);
      _checkBoxes(data, init: index == 0);
      yield data;
    }
  }
}
