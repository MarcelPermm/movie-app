import 'dart:math';

/// A solved network is a spanning tree. Rotations preserve its degree sum,
/// so powering every tile guarantees there are no loose ends.
class Circuit {
  final int side;
  final List<int> solution;
  final List<int> pieces;
  final List<(int, int)> _history = [];
  final Set<int> live = {};
  int hints = 0;
  int get moves => _history.length;
  int get source => (side ~/ 2) * (side + 1);
  bool get won => live.length == pieces.length;

  Circuit(this.side, int seed)
    : assert(side >= 3),
      solution = List.filled(side * side, 0),
      pieces = List.filled(side * side, 0) {
    final rng = Random(seed);
    final stack = [source];
    while (stack.isNotEmpty) {
      final cell = stack.last;
      final choices = [
        for (int d = 0; d < 4; d++)
          if (_neighbor(cell, d) >= 0 && solution[_neighbor(cell, d)] == 0) d,
      ];
      if (choices.isEmpty) {
        stack.removeLast();
        continue;
      }
      final d = choices[rng.nextInt(choices.length)];
      final next = _neighbor(cell, d);
      solution[cell] |= 1 << d;
      solution[next] |= 1 << ((d + 2) % 4);
      stack.add(next);
    }
    for (int i = 0; i < pieces.length; i++) {
      pieces[i] = solution[i];
      for (int turns = rng.nextInt(4); turns > 0; turns--) {
        pieces[i] = rotate(pieces[i]);
      }
    }
    _trace();
    if (won) {
      pieces[0] = rotate(pieces[0]);
      _trace();
    }
  }
  int _neighbor(int i, int d) => switch (d) {
    0 => i - side,
    1 => i % side == side - 1 ? -1 : i + 1,
    2 => i + side < pieces.length ? i + side : -1,
    _ => i % side == 0 ? -1 : i - 1,
  };
  static int rotate(int m) => ((m << 1) & 15) | (m >> 3);
  void _trace() {
    live
      ..clear()
      ..add(source);
    final next = [source];
    while (next.isNotEmpty) {
      final i = next.removeLast();
      for (int d = 0; d < 4; d++) {
        if ((pieces[i] & (1 << d)) == 0) continue;
        final j = _neighbor(i, d);
        if (j >= 0 && (pieces[j] & (1 << ((d + 2) % 4))) != 0 && live.add(j)) next.add(j);
      }
    }
  }

  void _set(int i, int mask) {
    _history.add((i, pieces[i]));
    pieces[i] = mask;
    _trace();
  }

  void turn(int i) {
    final mask = rotate(pieces[i]);
    if (mask != pieces[i] && !won) _set(i, mask);
  }

  int hint() {
    if (won) return -1;
    // Extend the correct part of the network from the battery.
    final queue = [source];
    final seen = {source};
    for (var k = 0; k < queue.length; k++) {
      final i = queue[k];
      if (pieces[i] != solution[i]) {
        hints++;
        _set(i, solution[i]);
        return i;
      }
      for (int d = 0; d < 4; d++) {
        final j = _neighbor(i, d);
        if (j >= 0 && (solution[i] & (1 << d)) != 0 && seen.add(j)) queue.add(j);
      }
    }
    return -1;
  }

  void undo() {
    if (_history.isEmpty) return;
    final (i, piece) = _history.removeLast();
    pieces[i] = piece;
    _trace();
  }
}

class PairDeck {
  final int players;
  final List<int> cards;
  final List<int> scores;
  final Set<int> found = {};
  int? first, second;
  int active = 0, attempts = 0;
  bool get won => found.length == cards.length;
  bool get comparing => second != null;
  bool showing(int i) => found.contains(i) || first == i || second == i;
  PairDeck(this.players, List<int> symbols, {Random? random})
    : assert(players == 1 || players == 2),
      assert(symbols.toSet().length == symbols.length),
      scores = List.filled(players, 0),
      cards = ([...symbols, ...symbols]..shuffle(random));
  bool flip(int i) {
    if (comparing || showing(i)) return false;
    if (first == null) {
      first = i;
    } else {
      second = i;
      attempts++;
    }
    return true;
  }

  void resolve() {
    if (!comparing) return;
    if (cards[first!] == cards[second!]) {
      scores[active]++;
      found
        ..add(first!)
        ..add(second!);
    } else {
      active = (active + 1) % players;
    }
    first = second = null;
  }
}
