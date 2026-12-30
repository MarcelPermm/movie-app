import 'dart:math';

import 'library.dart';

/// Keep single and reverse prompts unambiguous even when learners add
/// a second definition or another translation to their personal dictionary.
String _normalize(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll('’', "'")
    .replaceAll('‘', "'")
    .replaceAll(RegExp(r'\s+'), ' ');
String _typed(String text) => _normalize(text)
    .replaceAll(RegExp("[’'¿¡.,!?]"), '')
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .trim();

class AtlasQuestion {
  AtlasQuestion(this.word, List<AtlasWord> bank, {required this.direct, Random? random}) {
    String ask(AtlasWord w) => direct ? w.term : w.meaning;
    String reply(AtlasWord w) => direct ? w.meaning : w.term;
    prompt = ask(word);
    answer = reply(word);
    final accepted = {_normalize(answer)};
    final candidates = <AtlasWord>[];
    for (final w in bank) {
      if (_normalize(ask(w)) == _normalize(prompt)) {
        accepted.add(_normalize(reply(w)));
      } else {
        candidates.add(w);
      }
    }
    expected = accepted.map(_typed).toSet();
    candidates.shuffle(random);
    bool related(AtlasWord w) => w.n == word.n && w.l == word.l;
    options = [answer];
    for (final w in candidates.where(related).followedBy(candidates)) {
      if (!accepted.add(_normalize(reply(w)))) continue;
      options.add(reply(w));
      if (options.length == 4) break;
    }
    options.shuffle(random);
  }
  final AtlasWord word;
  final bool direct;
  late final String prompt, answer;
  late final List<String> options;
  late final Set<String> expected;
  bool accepts(String input) => _typed(input).isNotEmpty && expected.contains(_typed(input));
}

class AtlasPairs {
  AtlasPairs(List<AtlasWord> words, {Random? random})
    : pack = words.take(words.length == 5 ? 3 : 4).toList() {
    order = List.generate(pack.length, (i) => i)..shuffle(random);
  }

  final List<AtlasWord> pack;
  late final List<int> order;
  final Set<int> matched = {}, mistakes = {};
  int? selected;
  String message = '';
  bool get done => matched.length == pack.length;

  void select(int i) {
    if (matched.contains(i)) return;
    selected = i;
    message = '';
  }

  /// Only return a result on completion of a pair. The record is credited to
  /// the exact meaning chosen, preserving the order of all tiles on screen.
  (AtlasWord, bool)? answer(int index) {
    final left = selected;
    if (left == null) {
      message = 'Сначала выбери слово слева.';
      return null;
    }
    final right = order[index];
    if (matched.contains(right)) return null;
    final a = pack[left], b = pack[right];
    final sameMeaning = _normalize(a.meaning) == _normalize(b.meaning);
    if (!sameMeaning && _normalize(a.term) != _normalize(b.term)) {
      mistakes.add(left);
      message = 'Попробуй ещё. «${a.term}» — ${a.meaning}.';
      return null;
    }
    if (left != right) {
      if (!sameMeaning) {
        pack[left] = b;
        pack[right] = a;
      }
      order[order.indexOf(left)] = right;
      order[index] = left;
    }
    matched.add(left);
    selected = null;
    message = 'Пара найдена!';
    return (pack[left], !mistakes.contains(left));
  }
}
