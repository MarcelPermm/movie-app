const dailyKeys = ['ЙЦУКЕНГШЩЗХЪ', 'ФЫВАПРОЛДЖЭ', 'ЯЧСМИТЬБЮЁ'];
final dailyWords = <String, String>{
  for (final e in const {
    'На кухне':
        'БАТОН СУШКА БУЛКА ЛИМОН БАНАН ТЫКВА СЛИВА ГРУША ПЕРЕЦ САХАР САЛАТ МАСЛО ВИЛКА ЛОЖКА ЧАШКА ДОСКА МИСКА НОЖИК ПОВАР МАНГО СЁМГА КЕФИР ЯГОДА ПАСТА КРУПА ВИШНЯ БОКАЛ УКРОП ПЛИТА СЫРОК ЛАПША КАКАО',
    'Дома':
        'ДИВАН ПОЛКА ЛАМПА КОВЁР СТЕНА ДВЕРЬ ПАКЕТ СУМКА ЩЁТКА ТАПКИ ЗАМОК КНИГА ГУБКА ПУЛЬТ БЕЛЬЁ ПОЧТА ВАННА ДОСУГ ДОСКИ НАБОР ШАПКА ВЕНИК СВЕЧА РАДИО ЧЕХОЛ КУХНЯ',
    'Природа':
        'ВЕТЕР БУРАН ТУМАН ТРАВА ДОЖДЬ ЗЕМЛЯ СКАЛА ПЕСОК ОКЕАН БЕРЕГ РУЧЕЙ ОЗЕРО ТРОПА СОСНА ОСИНА ОЛЬХА ДУБОК ВЕСНА ОСЕНЬ СТУЖА МОРОЗ ВИХРЬ ГРОЗА ЗАКАТ ВОЛНА ТАЙГА ШТОРМ РУЧЬИ ПЛАМЯ ЛЕСОК ЗАЛИВ ПОТОК ОБРЫВ ИСКРА ШИШКА СКЛОН ОВРАГ',
    'Животные':
        'КОШКА БЕЛКА ЧАЙКА ЦАПЛЯ КАБАН БАРАН МЫШКА АКУЛА ПТИЦА ВЫДРА ОЛЕНЬ ЗЕБРА КОАЛА ПАНДА ЖИРАФ БИЗОН ОСЛИК БОБЁР ХОМЯК ЗАЙКА ШМЕЛЬ ВОРОН ДРОЗД СОКОЛ ФИЛИН ДЯТЕЛ КОМАР ЩЕНОК ЁЖИХА ИНДЮК ХОРЁК',
    'В городе':
        'УЛИЦА ШКОЛА МУЗЕЙ СЦЕНА ТЕАТР РЫНОК ПОЕЗД МЕТРО ЗАВОД ГОРОД БАШНЯ ШОССЕ ТАКСИ КАТЕР ТРУБА АРЕНА ОТЕЛЬ ГАРАЖ БИЛЕТ КАССА КИОСК АФИША ЛАВКА АЛЛЕЯ РАЙОН БАРЖА РЕЛЬС САЛОН',
    'Свободное время':
        'СПОРТ ГОНКА ТАНЕЦ ПЕСНЯ ФИЛЬМ ГЕРОЙ КАРТА РАУНД ПОХОД ЛОДКА САНКИ КОНЁК ВЕСЛО РОЛИК ОТДЫХ ЗВУКИ РОЯЛЬ КУКЛА ШАШКИ ФОКУС ШУТКА МЯЧИК МАСКА ПЬЕСА ШОРТЫ БЕГУН КУБОК СЛАЙД СТАРТ ФИНИШ',
    'Вещи':
        'БРЮКИ БЛУЗА МАЙКА КЕПКА КОФТА НОСОК ТАПОК ШЛЯПА ТУФЛИ ФОРМА ЖИЛЕТ ХАЛАТ ТКАНЬ ЖАКЕТ БАНКА ВЕДРО ЛЕНТА ШПРИЦ МАРКА РАЦИЯ ПЕНАЛ КИСТЬ МЕЛОК КУБИК МИШКА ЛЕЙКА НИТКА ПЯТНО ПАРТА РАМКА ШАРИК',
  }.entries)
    for (final word in e.value.split(' ')) word: e.key,
};

enum MatchKind { empty, absent, other, exact }

List<MatchKind> checkWord(String answer, String guess) {
  final result = List.filled(5, MatchKind.absent);
  final spare = <String, int>{};
  for (var i = 0; i < 5; i++) {
    if (answer[i] == guess[i]) {
      result[i] = MatchKind.exact;
    } else {
      spare[answer[i]] = (spare[answer[i]] ?? 0) + 1;
    }
  }
  for (var i = 0; i < 5; i++) {
    if (result[i] != MatchKind.exact && (spare[guess[i]] ?? 0) > 0) {
      result[i] = MatchKind.other;
      spare[guess[i]] = spare[guess[i]]! - 1;
    }
  }
  return result;
}

int dailyId(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(2025)).inDays;

class DailyRound {
  final String answer;
  DailyRound(this.answer);
  final attempts = <String>[];
  String input = '';
  int? hint;
  bool get won => attempts.lastOrNull == answer;
  bool get done => won || attempts.length >= 6;
  bool get canHint => !done && attempts.length >= 2 && hint == null;
  bool known(int i) => hint == i || attempts.any((w) => w[i] == answer[i]);
  void reveal() {
    if (canHint) {
      hint = List.generate(5, (i) => i).where((i) => !known(i)).firstOrNull;
    }
  }

  bool submit() {
    if (done || input.length != 5 || attempts.contains(input) || !valid(input)) return false;
    attempts.add(input);
    input = '';
    return true;
  }

  static bool valid(String s) => RegExp(r'^[А-ЯЁ]{0,5}$').hasMatch(s);
  factory DailyRound.today(int day, Map<String, dynamic>? data) {
    final r = DailyRound(dailyWords.keys.elementAt((day * 97) % dailyWords.length));
    if (data?['day'] != day) return r;
    final moves = data?['moves'];
    if (moves is List) {
      for (final word in moves) {
        if (word is! String || word.length != 5 || !valid(word) || r.done) break;
        r.input = word;
        r.submit();
      }
    }
    final draft = data?['draft'], index = data?['hint'];
    r.input = !r.done && draft is String && valid(draft) ? draft : '';
    if (index is int && index >= 0 && index < 5) r.hint = index;
    return r;
  }
  Map<String, dynamic> export(int id) => {'day': id, 'moves': attempts, 'draft': input, 'hint': hint};
}
