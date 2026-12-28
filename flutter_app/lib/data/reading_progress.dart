import '../core/local_store.dart';
import '../models/book.dart';

/// Page numbers are scoped by edition. Notes stay available after completion.
class ReadingProgress {
  final Book book;
  final int page;
  final Map<String, String> notes;
  final int updated;

  const ReadingProgress(this.book, this.page, this.notes, this.updated);

  int? get total => (book.pageCount ?? 0) > 0 ? book.pageCount : null;
  double? get fraction => total == null ? null : (page / total!).clamp(0.0, 1.0);
  String get label => total == null ? 'Страница $page' : '$page из $total · ${(100 * fraction!).floor()}%';

  static String key(int user) => 'reading::u$user';

  static ReadingProgress? _decode(dynamic value) {
    if (value is! Map || value['book'] is! Map || value['page'] is! int || value['page'] < 1) return null;
    final book = Book.fromJson(Map<String, dynamic>.from(value['book'] as Map));
    if (book.bookId.isEmpty) return null;
    final raw = value['notes'];
    final notes = <String, String>{
      if (raw is Map)
        for (final e in raw.entries)
          if (e.value is String && (int.tryParse('${e.key}') ?? 0) > 0) '${e.key}': e.value as String,
    };
    return ReadingProgress(
      book,
      value['page'] as int,
      notes,
      value['updated'] is int ? value['updated'] as int : 0,
    );
  }

  static ReadingProgress? find(int user, String bookId) => _decode(LocalStore.readMap(key(user))?[bookId]);

  static List<ReadingProgress> all(int user) =>
      (LocalStore.readMap(key(user)) ?? {}).values.map(_decode).whereType<ReadingProgress>().toList()
        ..sort((a, b) => b.updated.compareTo(a.updated));

  static Future<void> save(int user, Book book, int page, {String? note, bool moveBookmark = true}) async {
    if (user != LocalStore.activeOwner) throw StateError('Аккаунт изменился');
    if (book.bookId.isEmpty || page < 1 || ((book.pageCount ?? 0) > 0 && page > book.pageCount!)) {
      throw ArgumentError('Неверный номер страницы');
    }
    final data = LocalStore.readMap(key(user)) ?? <String, dynamic>{};
    final old = _decode(data[book.bookId]);
    final notes = <String, String>{...?old?.notes};
    if (note != null) {
      if (note.trim().isEmpty) {
        notes.remove('$page');
      } else {
        notes['$page'] = note.trim();
      }
    }
    data[book.bookId] = {
      'book': {
        'book_id': book.bookId,
        'title': book.title,
        'author': book.author,
        'cover': book.cover,
        'page_count': book.pageCount ?? old?.total,
      },
      'page': moveBookmark ? page : old?.page ?? page,
      'notes': notes,
      'updated': DateTime.now().millisecondsSinceEpoch,
    };
    await LocalStore.writeMap(key(user), data, requireSuccess: true);
  }
}
