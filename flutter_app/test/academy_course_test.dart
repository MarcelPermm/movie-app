import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/course.dart';
import 'package:movie_app/academy/models.dart';
import 'package:movie_app/academy/play_round.dart';
import 'package:movie_app/learning/captions.dart';

void main() {
  test('Те же 12 глав, 60 ситуаций и значения для каждого языка на каждом уровне', () {
    expect(chapterTitles, hasLength(12));
    expect(chapterScenes, hasLength(chapterTitles.length));
    expect(lessonsPerChapter, 5);
    expect(lessonCount, chapterTitles.length * lessonsPerChapter);
    for (final level in SkillLevel.values) {
      final en = course(StudyLanguage.en, level);
      final es = course(StudyLanguage.es, level);
      expect(en, hasLength(lessonCount));
      expect(es, hasLength(lessonCount));
      for (var i = 0; i < lessonCount; i++) {
        expect(es[i].ru, en[i].ru);
        expect(es[i].meaning, en[i].meaning);
        expect(es[i].text, isNot(en[i].text));
        expect(es[i].cue, isNot(en[i].cue));
      }
    }
  });

  for (final language in StudyLanguage.values) {
    final data = [for (final level in SkillLevel.values) course(language, level)];
    test('${language.name} · Уникальные реплики и цели для пропусков и пар', () {
      final all = data.expand((level) => level).toList();
      expect(all, hasLength(180));
      for (final get in <String Function(Line)>[
        (l) => l.ru,
        (l) => l.text,
        (l) => l.word,
        (l) => l.meaning,
      ]) {
        expect(all.map((l) => normalAnswer(get(l))).toSet(), hasLength(all.length));
      }
      for (final line in all) {
        final gap = gapText(line);
        expect(gap, contains('_____'), reason: line.text);
        expect(
          gap.toLowerCase().replaceFirst('_____', line.word.toLowerCase()),
          line.text.toLowerCase(),
        );
        final target = ' ${normalAnswer(line.word)} ';
        expect(' ${normalAnswer(gap)} ', isNot(contains(target)));
        expect(' ${normalAnswer(line.cue)} ', isNot(contains(target)), reason: line.cue);
        for (final value in [line.ru, line.text, line.cue, line.word, line.meaning]) {
          expect(value.trim(), isNotEmpty);
          expect(value.trim(), value);
          expect(value, isNot(contains('  ')));
        }
        for (final sentence in [line.cue, line.text]) {
          expect(sentence, isNot(matches(RegExp('[А-Яа-яЁё]'))));
          expect(sentence, matches(RegExp(r'[.?!]$')));
          if (language == StudyLanguage.es) {
            expect('¿'.allMatches(sentence).length, '?'.allMatches(sentence).length, reason: sentence);
            expect('¡'.allMatches(sentence).length, '!'.allMatches(sentence).length, reason: sentence);
          }
        }
      }
    });

    test('${language.name} · В каждой главе растёт средняя длина фраз', () {
      for (var start = 0; start < lessonCount; start += lessonsPerChapter) {
        var previous = 0;
        for (final lines in data) {
          final chapter = lines.skip(start).take(lessonsPerChapter);
          final count = chapter.fold<int>(0, (n, line) => n + wordPattern.allMatches(line.text).length);
          expect(count, greaterThan(previous), reason: chapterTitles[start ~/ lessonsPerChapter]);
          expect(chapter.map((line) => line.cue).toSet(), hasLength(lessonsPerChapter));
          previous = count;
        }
      }
    });
  }
}
