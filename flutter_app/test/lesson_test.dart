import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/learning/captions.dart';
import 'package:movie_app/learning/lesson.dart';
import 'package:movie_app/learning/video_captions.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  test('SRT and VTT, styling, overlapping lines, seeks and pauses', () {
    final track = SubtitleFile.parse(
      '\ufeffWEBVTT\r\n\r\ncue-a\r\n00:01.250 --> 00:02.500 line:90%\r\n<i>Hello</i>\r\nagain\r\n\r\n2\r\n00:00:02,000 --> 00:00:03,000\r\nHola &amp; adiós',
    );
    expect(track.at(1249), isEmpty);
    expect(track.at(1250), 'Hello again');
    expect(track.at(2000), 'Hello again Hola & adiós');
    expect(track.at(2500), 'Hola & adiós');
    expect(track.at(3000), isEmpty);
    expect(track.at(1600), 'Hello again');
    expect(() => SubtitleFile.parse('Bad file'), throwsFormatException);
    expect(() => SubtitleFile.parse('00:12.000 --> 00:11.000\nToo late'), throwsFormatException);
  });
  test('Only valid player snapshots with bounded length are accepted', () {
    expect(VideoCaption.read({'ms': 10, 'text': '<b>¡Sí!</b>', 'ended': true})!.line, '¡Sí!');
    expect(VideoCaption.read('{"ms":500,"text":"here","ended":true}')!.ended, isTrue);
    for (final data in [
      null,
      'bad',
      {'ms': -1, 'text': 'a'},
      {'ms': 1, 'text': 'a' * 601},
      {'text': 'a', 'ms': '1'},
    ]) {
      expect(VideoCaption.read(data), isNull);
    }
  });
  test('English and Spanish dictionaries load offline and preserve accents and contractions', () async {
    final en = await Lexicon.load(StudyLanguage.en);
    final es = await Lexicon.load(StudyLanguage.es);
    expect(en.entries.length, greaterThan(40000));
    expect(es.entries.length, greaterThan(20000));
    expect(subtitleTokens("Don’t go, ¿cómo estás?").where(wordPattern.hasMatch), [
      'Don’t',
      'go',
      'cómo',
      'estás',
    ]);
    expect(en.lookup("DON’T"), contains('не'));
    expect(en.lookup("friends"), contains('друзья'));
    expect(es.lookup('Quiero'), contains('хочу'));
    expect(es.lookup('sé'), isNot(es.lookup('se')));
    expect(es.lookup('conoces'), isNotNull);
    expect(es.lookup('gracias'), 'спасибо');
    expect(es.lookup('qzxqzx'), isNull);
  });
  test(
    'Quiz uses real encountered words, favorites first, mistakes persist per language and account',
    () async {
      final lesson = Lesson(123);
      await lesson.select(StudyLanguage.en);
      lesson.observe('Never forget this beautiful house again tomorrow.');
      final w = lesson.term('house', 'the house')!;
      lesson.toggle(w);
      final quiz = lesson.quiz();
      expect(quiz.length, 5);
      expect(quiz.first.term.word, 'house');
      for (final q in quiz) {
        expect(q.choices.toSet().length, 4);
        expect(q.choices, contains(q.term.answer));
      }
      lesson.record(w, false);
      lesson.resetEpisode();
      expect(lesson.quiz(), isEmpty);
      expect(lesson.quiz(vocabulary: true).single.term.word, 'house');
      await lesson.select(StudyLanguage.es);
      expect(lesson.saved, isEmpty);
      final other = Lesson(321);
      await other.select(StudyLanguage.en);
      expect(other.saved, isEmpty);
      await lesson.select(StudyLanguage.en);
      expect(lesson.missed('house'), isTrue);
      expect(lesson.saved.single.example, isEmpty);
      lesson.record(w, true);
      expect(lesson.missed('house'), isFalse);
      lesson.toggle(w);
      expect(lesson.saved, isEmpty);
    },
  );
}
