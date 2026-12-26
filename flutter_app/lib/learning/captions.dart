import 'dart:math';

final wordPattern = RegExp(r"[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+(?:['’\-][A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+)*");
String normalized(String text) => text.toLowerCase().replaceAll('’', "'");
Iterable<String> subtitleTokens(String text) sync* {
  var last = 0;
  for (final m in wordPattern.allMatches(text)) {
    if (m.start > last) yield text.substring(last, m.start);
    yield m[0]!;
    last = m.end;
  }
  if (last < text.length) yield text.substring(last);
}

String cleanCaption(String text) => text
    .replaceAll(RegExp(r'<[^>]*>|\{\\[^}]*\}'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class Caption {
  final int from, until;
  final String text;
  const Caption(this.from, this.until, this.text);
}

class SubtitleFile {
  final List<Caption> lines;
  SubtitleFile._(this.lines);
  static final _timing = RegExp(
    r'^(?:\d{1,3}:)?\d{1,2}:\d{2}[.,]\d{1,3}\s+-->\s+(?:\d{1,3}:)?\d{1,2}:\d{2}[.,]\d{1,3}',
  );
  static int _ms(String text) {
    final parts = text.split(RegExp('[:,.]'));
    final milli = int.parse(parts.removeLast().padRight(3, '0'));
    return parts.fold<int>(0, (n, v) => n * 60 + int.parse(v)) * 1000 + milli;
  }

  static SubtitleFile parse(String raw) {
    if (raw.length > 2000000) throw const FormatException('Файл слишком большой. Максимум 2 МБ.');
    final rows = <Caption>[];
    final parts = raw.replaceAll('\uFEFF', '').replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    for (var i = 0; i < parts.length; i++) {
      final match = _timing.firstMatch(parts[i].trim());
      if (match == null) continue;
      final times = match[0]!.split('-->').map((v) => _ms(v.trim())).toList();
      final buf = StringBuffer();
      while (i + 1 < parts.length &&
          parts[i + 1].trim().isNotEmpty &&
          !_timing.hasMatch(parts[i + 1].trim())) {
        buf.write(' ${parts[++i]}');
      }
      final text = cleanCaption(buf.toString());
      if (times.last > times.first && text.isNotEmpty && text.length <= 600) {
        rows.add(Caption(times.first, times.last, text));
      }
    }
    if (rows.isEmpty) throw const FormatException('Нужны субтитры SRT или VTT с таймкодами.');
    rows.sort((a, b) => a.from.compareTo(b.from));
    return SubtitleFile._(rows);
  }

  String at(int ms) {
    var a = 0, b = lines.length;
    while (a < b) {
      final m = (a + b) ~/ 2;
      if (lines[m].from <= ms) {
        a = m + 1;
      } else {
        b = m;
      }
    }
    final texts = <String>[];
    for (var i = a - 1; i >= max(0, a - 6); i--) {
      if (lines[i].until > ms) texts.add(lines[i].text);
    }
    return texts.reversed.toSet().join(' ');
  }
}
