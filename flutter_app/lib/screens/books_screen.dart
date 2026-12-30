import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/book_repository.dart';
import '../data/profile_repository.dart';
import '../models/book.dart';
import '../theme.dart';
import '../widgets/ai_panel.dart';
import '../widgets/common.dart';
import '../widgets/poster_card.dart';
import '../widgets/media_header.dart';
import '../widgets/rating_sheet.dart';
import '../widgets/reading_card.dart';
import '../widgets/sub_tabs.dart';
import 'ai_suggest_screen.dart';
import 'book_detail_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';

/// Раздел «Книги»: те же пять вкладок, что в книжном режиме сайта.
class BooksScreen extends StatefulWidget {
  const BooksScreen({super.key});

  @override
  State<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends State<BooksScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BookRepository>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BookRepository>();

    return SubTabView(
      header: MediaHeader(
        title: 'Книги',
        searchLabel: 'Поиск книг',
        onSearch: _openSearch,
        onSuggest: _openAdvice,
      ),
      tabs: [
        SubTab(label: 'Моя полка', builder: (_) => const BooksDiscoverTab()),
        SubTab(label: 'Дневник', count: repo.read.length, builder: (_) => const BookListTab(showRead: true)),
        SubTab(
          label: 'Хочу прочесть',
          count: repo.wishlist.length,
          builder: (_) => const BookListTab(showRead: false),
        ),
        SubTab(label: 'Профиль', builder: (_) => const BookProfileTab()),
      ],
    );
  }

  void _openAdvice() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Что почитать')),
          body: AiSuggestTab<Book>(
            hint: 'Например, короткая история в дорогу',
            examples: const [
              'Фантастика',
              'На вечер',
              'В дорогу',
              'Научпоп про мозг',
              'Как «Дюна», но не фантастика',
              'Русская проза XX века',
            ],
            emptyEmoji: '📚',
            prompt: 'Какая книга тебе сейчас подойдёт? Выбери тему или опиши, что хочется почитать.',
            fetch: (query) => context.read<ProfileRepository>().suggestBooks(query: query),
            cardBuilder: (context, book) => _SuggestedBookCard(book: book),
          ),
        ),
      ),
    );
  }

  void _openSearch() {
    final repo = context.read<BookRepository>();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          hint: 'Название книги или автор',
          onSearch: (query) async {
            final found = await repo.search(query);
            return found
                .map(
                  (b) => SearchResult(
                    title: b.title,
                    subtitle: b.author,
                    imageUrl: b.coverUrl,
                    fallbackEmoji: '📖',
                    payload: b,
                  ),
                )
                .toList();
          },
          // Открываем карточку — как в кино. Раньше поиск молча добавлял книгу
          // в список, и посмотреть описание перед этим было негде.
          onPick: (searchContext, result) => Navigator.of(
            searchContext,
          ).push(MaterialPageRoute(builder: (_) => BookDetailScreen(book: result.payload as Book))),
        ),
      ),
    );
  }
}

/// Вкладка «Открытие» — подборка популярного из Google Books.
class BooksDiscoverTab extends StatefulWidget {
  const BooksDiscoverTab({super.key});

  @override
  State<BooksDiscoverTab> createState() => _BooksDiscoverTabState();
}

class _BooksDiscoverTabState extends State<BooksDiscoverTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BookRepository>().loadPopular();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BookRepository>();
    final books = repo.popular;

    Future<void> reload() => repo.loadPopular(forceRefresh: true);
    return RefreshIndicator(
      onRefresh: reload,
      color: AppColors.gold,
      backgroundColor: AppColors.sheet,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: ReadingCard(
              onOpen: (book) => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => BookDetailScreen(book: book))),
            ),
          ),
          if (books.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
                child: Center(
                  child: repo.loadingPopular
                      ? CircularProgressIndicator(color: AppColors.gold)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.menu_book_outlined, size: 38, color: AppColors.textDim),
                            const SizedBox(height: 10),
                            const Text('Подборка пока недоступна'),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: reload,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Повторить'),
                            ),
                          ],
                        ),
                ),
              ),
            )
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
                child: Text('Популярные книги', style: AppText.display(25, height: 1.3)),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
              sliver: SliverLayoutBuilder(
                builder: (context, c) => SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: ((c.crossAxisExtent + 44) / 190).floor().clamp(2, 10),
                    childAspectRatio: .54,
                    crossAxisSpacing: 18,
                    mainAxisSpacing: 24,
                  ),
                  itemCount: books.length,
                  itemBuilder: (context, i) {
                    final book = books[i];
                    return PosterCard(
                      title: book.title,
                      subtitle: book.author,
                      imageUrl: book.coverUrl,
                      fallbackEmoji: '📖',
                      // Отметка «уже читал» приходит с сервера вместе с подборкой,
                      // но локальные списки свежее — сверяемся с ними.
                      badge: repo.ratingOf(book.bookId),
                      bookmarked: repo.isInWishlist(book.bookId),
                      onBookmark: repo.isRead(book.bookId)
                          ? null
                          : () => repo.isInWishlist(book.bookId)
                                ? repo.removeFromWishlist(book.bookId)
                                : repo.addToWishlist(book),
                      onTap: () => Navigator.of(
                        context,
                      ).push(MaterialPageRoute(builder: (_) => BookDetailScreen(book: book))),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Дневник и список «хочу прочесть» — отличаются только источником.
class BookListTab extends StatelessWidget {
  final bool showRead;

  const BookListTab({super.key, required this.showRead});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BookRepository>();
    final books = showRead ? repo.read : repo.wishlist;

    return RefreshIndicator(
      color: AppColors.gold,
      backgroundColor: AppColors.sheet,
      onRefresh: () => context.read<BookRepository>().refresh(),
      child: books.isEmpty
          ? EmptyHint(
              emoji: '📚',
              text: showRead ? 'Здесь появятся прочитанные книги' : 'Список «хочу прочесть» пуст',
            )
          : PosterGrid(
              itemCount: books.length,
              itemBuilder: (context, i) => PosterCard(
                title: books[i].title,
                subtitle: books[i].author,
                imageUrl: books[i].coverUrl,
                badge: books[i].rating,
                fallbackEmoji: '📖',
                onTap: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => BookDetailScreen(book: books[i]))),
                onLongPress: () => _showActions(context, books[i]),
              ),
            ),
    );
  }

  void _showActions(BuildContext context, Book book) {
    final repo = context.read<BookRepository>();

    showActionSheet(
      context,
      title: book.title,
      actions: (sheetContext) => [
        if (!showRead)
          ListTile(
            leading: Icon(Icons.check_circle_outline, color: AppColors.green),
            title: const Text('Отметить прочитанной'),
            onTap: () {
              Navigator.pop(sheetContext);
              repo.markRead(book);
            },
          ),
        ListTile(
          leading: Icon(Icons.star_outline, color: AppColors.gold),
          title: Text(book.rating == null ? 'Поставить оценку' : 'Изменить оценку'),
          onTap: () async {
            Navigator.pop(sheetContext);
            final rating = await pickRating(context, title: book.title, current: book.rating);
            if (rating != null && context.mounted) await repo.rate(book, rating);
          },
        ),
        ListTile(
          leading: Icon(Icons.delete_outline, color: AppColors.red),
          title: const Text('Удалить'),
          onTap: () {
            Navigator.pop(sheetContext);
            showRead ? repo.removeFromRead(book.bookId) : repo.removeFromWishlist(book.bookId);
          },
        ),
      ],
    );
  }
}

/// Карточка из подборки AI: обложка плюс объяснение, почему это предложено.
class _SuggestedBookCard extends StatelessWidget {
  final Book book;

  const _SuggestedBookCard({required this.book});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: PosterCard(
            title: book.title,
            subtitle: book.author,
            imageUrl: book.coverUrl,
            fallbackEmoji: '📖',
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => BookDetailScreen(book: book))),
          ),
        ),
        if (book.aiReason != null) AiReasonNote(book.aiReason!),
      ],
    );
  }
}
