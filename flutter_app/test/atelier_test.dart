import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trips_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Archive extends ApiClient {
  _Archive(super.session);

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path != '/trips') return [];
    return [
      for (var i = 1; i <= 300; i++) Trip(id: i, name: 'Архив $i', startDate: '${2000 + i % 20}-03-04').toJson(),
      const Trip(
        id: 301,
        name: 'Каникулы',
        eventType: 'group',
        startDate: '2010-12-30',
        endDate: '2011-01-03',
      ).toJson(),
      const Trip(id: 302, name: 'Орёл', parentId: 301, startDate: '2010-12-30').toJson(),
    ];
  }
}

void main() {
  testWidgets('Поиск среди 300 поездок по городу внутри маршрута и обоим годам, отмена фильтров', (t) async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    final api = _Archive(Session());
    addTearDown(api.dispose);
    final repo = TripRepository(api: api, session: api.session);
    addTearDown(repo.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: repo,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: TripsScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Прошли'));
    await t.pumpAndSettle();
    for (final query in ['2010 орел', ' ОРЁЛ  2011 ']) {
      await t.enterText(find.byType(TextField), query);
      await t.pumpAndSettle();
      expect(find.text('Каникулы'), findsOneWidget);
    }
    await t.enterText(find.byType(TextField), 'Орел 2012');
    await t.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
    await t.tap(find.text('Сбросить поиск и фильтры'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(find.text('Ничего не найдено'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
