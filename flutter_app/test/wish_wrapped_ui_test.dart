import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/data/profile_repository.dart';
import 'package:movie_app/data/wishlist_repository.dart';
import 'package:movie_app/models/wrapped.dart';
import 'package:movie_app/models/wishlist.dart';
import 'package:movie_app/screens/friend_wishlist_screen.dart';
import 'package:movie_app/screens/wishlist_screen.dart';
import 'package:movie_app/screens/wrapped_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final figures = <String, dynamic>{
  'year': 2025,
  'title': 'Year',
  'has_data': true,
  'travel': {
    'count': 1,
    'days': 3,
    'spent': 1789,
    'places': [
      {'name': 'Город', 'spent': 1789},
    ],
  },
  'money': {
    'total': 5111,
    'by_category': [
      {'name': 'Пример', 'amount': 5111},
    ],
  },
};

class _Api extends ApiClient {
  _Api(super.session);
  bool empty = false;
  final posts = <String>[];
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (method != 'GET') posts.add(path);
    if (path == '/wrapped') return figures;
    if (path == '/wishlist/preview') return {};
    if (path == '/wishlist/57') {
      return [
        {'id': 51, 'title': 'Тест', 'price': 2000, 'my_contribution': 700.5, 'contributed_total': 700.5},
      ];
    }
    if (path == '/wishlist/56' && !empty) {
      return [
        {'id': 44, 'title': 'Большие беспроводные наушники с чехлом', 'price': 12000},
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Session session;
  late _Api api;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    session = Session(
      ledger: LocalLedger(read: (_) => null, write: (_, _) {}),
    );
    await session.signIn({'id': 56});
    api = _Api(session);
  });
  tearDown(() => api.dispose());
  test('Скрытые итоги — ни расходов в маршруте, ни названий категорий в буфере', () {
    final source = Wrapped.fromJson(figures);
    final view = source.withoutFinances();
    expect(view.travel.places.single.spent, 0);
    expect(view.travel.spent, 0);
    expect(view.money.total, 0);
    expect(view.toShareText(), isNot(contains('Пример')));
    expect(source.toShareText(), contains('Пример'));
  });
  Future<void> open(WidgetTester t, Widget body, double w) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(w, 818);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<Session>.value(value: session),
          ChangeNotifierProvider(
            create: (_) => WishlistRepository(api: api, session: session),
          ),
          ChangeNotifierProvider(
            create: (_) => BudgetRepository(api: api, session: session),
          ),
          ChangeNotifierProvider(
            create: (_) => ProfileRepository(api: api, session: session),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: body),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Ошибка ввода не удаляет вклад и не раскрывает личную цель', (t) async {
    await Organizer.set('wish-51', {'saved': 77777});
    await open(
      t,
      const FriendWishlistScreen(
        friend: Friend(id: 57, username: 'tester', displayName: 'Друг'),
      ),
      320,
    );
    expect(find.textContaining('777,77'), findsNothing);
    await t.tap(find.text('Мой вклад 700,50 ₽'));
    await t.pumpAndSettle();
    expect(find.textContaining('могут увидеть ваше имя'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'oops');
    await t.tap(find.text('Подтвердить'));
    await t.pumpAndSettle();
    expect(find.text('Введите сумму больше нуля'), findsOneWidget);
    expect(api.posts, isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets('Пустые желания и ручной ввод после нераспознанной ссылки', (t) async {
    api.empty = true;
    await open(t, const WishlistScreen(), 320);
    expect(find.text('Вставить ссылку'), findsOneWidget);
    await t.tap(find.text('Добавить вручную'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(1), 'https://example.org/test');
    await t.tap(find.byTooltip('Подтянуть название и фото'));
    await t.pumpAndSettle();
    expect(find.textContaining('Заполните поля вручную'), findsOneWidget);
    expect(api.posts, isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets('Сохранение личной цели и отмена покупки не записывают деньги', (t) async {
    await open(t, const WishlistScreen(), 320);
    await t.tap(find.text('Копить'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '1500');
    await t.pumpAndSettle();
    await t.tap(find.text('Сохранить цель'));
    await t.pumpAndSettle();
    expect(Organizer.data['wish-44']['saved'], 150000);
    await t.tap(find.text('Моя цель'));
    await t.pumpAndSettle();
    await t.tap(find.text('Я купил это'));
    await t.pumpAndSettle();
    await t.tap(find.text('Проверить'));
    await t.pumpAndSettle();
    expect(find.text('Записать в расходы'), findsOneWidget);
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(api.posts, isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets('В скрытом режиме в выборе нет расходов, доступны переходы и стрелки', (t) async {
    await Organizer.set('privacy', true);
    await open(t, const WrappedScreen(year: 2025), 1160);
    expect(find.byTooltip('Показать суммы'), findsOneWidget);
    await t.tap(find.byTooltip('Выбрать раздел'));
    await t.pumpAndSettle();
    expect(find.text('Расходы'), findsNothing);
    await t.tap(find.text('Поездки').last);
    await t.pumpAndSettle();
    expect(find.textContaining('1 789'), findsNothing);
    await t.tap(find.byTooltip('Показать суммы'));
    await t.pumpAndSettle();
    expect(find.textContaining('1 789'), findsWidgets);
    await t.tap(find.byTooltip('Следующий раздел'));
    await t.pumpAndSettle();
    expect(find.textContaining('5 111'), findsWidgets);
    await t.tap(find.byTooltip('Скрыть суммы'));
    await t.pumpAndSettle();
    expect(find.textContaining('5 111'), findsNothing);
    expect(find.text('Пример'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
