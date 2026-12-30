import 'dart:convert';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:provider/provider.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/progress_sync.dart';
import 'package:movie_app/core/trip_aliases.dart';
import 'package:movie_app/screens/trip_wallet.dart';
import 'package:movie_app/screens/trip_wallet_store.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RoadStub extends ApiClient {
  _RoadStub(super.session, this.today, this.tomorrow);
  final String today, tomorrow;
  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path != '/trips') return [];
    return [Trip(id: 87, name: 'Тестовый маршрут', startDate: today, endDate: tomorrow).toJson()];
  }
}

class _TooBig extends Fake implements XFile {
  bool read = false;
  @override
  Future<int> length() async => 1024 * 1024 + 1;
  @override
  Future<Uint8List> readAsBytes() async {
    read = true;
    throw StateError('unexpected read');
  }
}

const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const _ticket = WalletItem('ticket', 'Вокзал', note: 'ТЕСТОВЫЙ КОД 123', image: _png, pinned: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(42);
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.classic;
  });
  test(
    'Временный номер, повторное сохранение и смена профиля не дублируют билет и не включают его в синхронизацию',
    () async {
      final wallet = TripWallet(42, -2000000011);
      await wallet.save(_ticket);
      expect(wallet.items().single.image, _png);
      expect(TripWallet(42, 88).items(), isEmpty);
      expect(jsonEncode(ProgressStore(42).snapshot()), isNot(contains('ТЕСТОВЫЙ КОД')));
      await TripAliases.record(42, '/trips', '-2000000011:stub', 87);
      expect(TripWallet(42, 87).items().single.title, 'Вокзал');
      await wallet.save(const WalletItem('ticket', 'Поезд'));
      expect(TripWallet(42, 87).items().single.title, 'Поезд');
      expect(LocalStore.readMap('tripWallet::u42')!.keys, ['87/ticket']);
      LocalStore.bind(43);
      expect(wallet.items(), isEmpty);
      expect(TripWallet(43, 87).items(), isEmpty);
      await expectLater(wallet.save(_ticket), throwsFormatException);
      LocalStore.bind(42);
      expect(wallet.items().single.title, 'Поезд');
    },
  );

  test('Сначала длина, затем сигнатура и декодирование. При отказе исходные билеты сохранены', () async {
    final wallet = TripWallet(42, 87);
    final oversized = _TooBig();
    await expectLater(wallet.readImage('x', oversized), throwsFormatException);
    expect(oversized.read, isFalse);
    await expectLater(
      wallet.readImage('x', XFile.fromData(Uint8List(48), mimeType: 'image/png')),
      throwsFormatException,
    );
    expect(await wallet.readImage('x', XFile.fromData(base64Decode(_png))), _png);
    for (var i = 0; i < 12; i++) {
      await wallet.save(WalletItem('tiny$i', 'Тест', image: _png));
    }
    await expectLater(wallet.save(_ticket), throwsFormatException);
    expect(wallet.items(), hasLength(12));
    await wallet.save(const WalletItem('address', 'Адрес', kind: WalletKind.place));
    expect(wallet.items().last.kind, WalletKind.place);
  });

  Finder key(String v) => find.byKey(ValueKey(v));
  Future<void> hit(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t, double width, {double scale = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width == 320 ? 568 : 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(body: TripWalletButton(tripId: 87, compact: width == 320)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text(_ticket.note), findsNothing);
    expect(find.text(_ticket.title), findsNothing);
    await hit(t, key('trip-wallet'));
    expect(find.text(_ticket.note), findsNothing);
    expect(find.byType(InteractiveViewer), findsNothing);
  }

  testWidgets('Маршрут, завтрашнее событие, возврат к сегодня и открытие закреплённого билета', (t) async {
    final today = ymd(DateTime.now());
    final tomorrow = ymd(DateUtils.addDaysToDate(DateTime.now(), 1));
    final api = _RoadStub(Session(), today, tomorrow);
    final repo = TripRepository(api: api, session: api.session);
    addTearDown(api.dispose);
    addTearDown(repo.dispose);
    await repo.load();
    await Organizer.update({
      'stop-87/${tomorrow}T06:20/morning': 'Ночной экспресс',
      'stopDetails-87/morning': {'address': 'Тестовый вокзал'},
    });
    await TripWallet(42, 87).save(_ticket);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: repo,
        child: MaterialApp(theme: buildAppTheme(), home: const TripDetailScreen(tripId: 87)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text(_ticket.title), findsNothing);
    expect(find.text(_ticket.note), findsNothing);
    await hit(t, key('trip-day-$tomorrow'));
    expect(key('event-morning'), findsOneWidget);
    expect(find.text('Дальше'), findsOneWidget);
    expect(find.text('Тестовый вокзал'), findsOneWidget);
    await hit(t, key('trip-today'));
    expect(key('trip-today'), findsNothing);
    expect(key('event-morning'), findsNothing);
    await hit(t, key('trip-wallet'));
    expect(find.text(_ticket.note), findsNothing);
    await hit(t, key('wallet-item-ticket'));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text(_ticket.note), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final id in AppThemeId.values) {
    for (final width in [320.0, 390.0, 430.0, 768.0, 1024.0, 1440.0, 1920.0]) {
      testWidgets('Из поездки до снимка за два касания · $id · $width', (t) async {
        AppTheme.notifier.value = id;
        final wallet = TripWallet(42, 87);
        await wallet.save(WalletItem('lobby', 'Очень длинное название • ' * 3, kind: WalletKind.reservation));
        await wallet.save(_ticket);
        await open(t, width, scale: width == 320 ? 2 : 1);
        expect(t.getTopLeft(key('wallet-item-ticket')).dy, lessThan(t.getTopLeft(key('wallet-item-lobby')).dy));
        await hit(t, key('wallet-item-ticket'));
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.text(_ticket.note), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.text(_ticket.note), findsNothing);
        expect(find.text(_ticket.title), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('Новая бронь, проверка ввода, повторное сохранение, отмена и подтверждение удаления', (t) async {
    final wallet = TripWallet(42, 87);
    await open(t, 320, scale: 2);
    await hit(t, key('wallet-add'));
    await hit(t, key('wallet-save'));
    expect(find.text('Укажи название.'), findsOneWidget);
    await hit(t, find.text('Бронь'));
    await t.enterText(key('wallet-title'), 'Тестовый отель');
    await t.enterText(key('wallet-note'), 'Только в подробностях');
    await hit(t, key('wallet-save'));
    expect(wallet.items().single.kind, WalletKind.reservation);
    expect(find.text('Только в подробностях'), findsNothing);
    await hit(t, find.text('Тестовый отель'));
    expect(find.text('Только в подробностях'), findsOneWidget);
    await hit(t, key('wallet-edit'));
    await t.enterText(key('wallet-title'), 'Адрес');
    await hit(t, key('wallet-save'));
    expect(wallet.items().single.title, 'Адрес');
    await hit(t, find.text('Адрес'));
    await hit(t, key('wallet-delete'));
    await hit(t, find.text('Отмена'));
    expect(wallet.items(), hasLength(1));
    await hit(t, key('wallet-delete'));
    await hit(t, find.text('Удалить'));
    expect(wallet.items(), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('Уход в фон прячет детали, смена владельца закрывает весь список', (t) async {
    await TripWallet(42, 87).save(_ticket);
    await open(t, 390);
    await hit(t, key('wallet-item-ticket'));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text(_ticket.note), findsNothing);
    expect(find.byType(InteractiveViewer), findsNothing);
    await hit(t, find.text('Показать запись'));
    expect(find.text(_ticket.note), findsOneWidget);
    LocalStore.bind(99);
    await t.pumpAndSettle();
    expect(find.text(_ticket.note), findsNothing);
    expect(find.text(_ticket.title), findsNothing);
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.textContaining('Профиль изменился'), findsOneWidget);
  });
}
