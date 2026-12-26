import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/widgets/source_check.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Проверяем переезд Videasy, но не ходим по посторонним ссылкам', () async {
    final requests = <Uri>[];
    final client = MockClient((req) async {
      requests.add(req.url);
      if (req.url.host == 'player.videasy.to') return http.Response('', 200);
      return http.Response('', 301, headers: {'location': 'https://player.videasy.to/movie/603'});
    });
    expect(await checkPlayerSource('videasy', client), 'Страница доступна');
    expect(requests.map((u) => u.host), ['player.videasy.net', 'player.videasy.to']);
    requests.clear();
    expect(await checkPlayerSource('2embed', client), 'Переход на другой адрес');
    expect(requests, hasLength(1));
  });
  test('Отличаем недоступный адрес от запрета сервера', () async {
    expect(
      await checkPlayerSource(
        'vidsrc',
        MockClient((_) async => throw http.ClientException('Failed host lookup')),
      ),
      contains('DNS'),
    );
    expect(
      await checkPlayerSource('2embed', MockClient((_) async => http.Response('', 403))),
      contains('403'),
    );
  });
}
