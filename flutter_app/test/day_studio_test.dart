import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/screens/today_screen.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/main.dart' show withRepositories;
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends ApiClient {
  _Offline(super.session);

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    throw ApiException('Нет сети');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final session = Session();
    await session.signIn({'id': 9, 'username': 'Тест'});
    final api = _Offline(session);
    addTearDown(api.dispose);
    await tester.pumpWidget(withRepositories(api));
    await tester.pumpAndSettle();
  }

  for (final theme in [
    AppThemeId.classic,
    AppThemeId.paper,
    AppThemeId.bento,
  ]) {
    testWidgets('Сегодня в теме ${theme.name} на 320, 390 и 1440 пикселей', (
      t,
    ) async {
      final before = AppTheme.notifier.value;
      addTearDown(() => AppTheme.notifier.value = before);
      AppTheme.notifier.value = theme;
      await open(t, const Size(320, 720));
      for (final size in [
        const Size(320, 720),
        const Size(390, 840),
        const Size(1440, 900),
      ]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('Трата'), findsOneWidget);
        expect(find.byTooltip('Скрыть суммы'), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      await t.tap(find.byTooltip('Скрыть суммы'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Показать суммы'), findsOneWidget);
      await t.tap(find.byTooltip('Показать суммы'));
      await t.pumpAndSettle();
      if (theme == AppThemeId.classic) {
        await t.tap(find.byTooltip('Языковой урок'));
        await t.pumpAndSettle();
        expect(find.text('К уроку'), findsOneWidget);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 3));
    });
  }
}
