import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/config.dart';
import 'package:movie_app/core/connection_check.dart';
import 'package:movie_app/core/http_factory.dart';

class _Stalled extends http.BaseClient {
  final body = StreamController<List<int>>();
  bool aborted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final abort = (request as http.AbortableRequest).abortTrigger!;
    unawaited(
      abort.then((_) {
        aborted = true;
        return body.close();
      }),
    );
    return http.StreamedResponse(body.stream, 200);
  }
}

void main() {
  test('Connection test only uses anonymous requests to our own API', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.origin, Uri.parse(Config.apiBaseUrl).origin);
      expect(request.url.queryParameters.containsKey('user_id'), isFalse);
      expect(request.headers.containsKey('authorization'), isFalse);
      if (request.url.path.endsWith('/ping')) return http.Response('{"ok":true}', 200);
      if (request.url.path.endsWith('/genres')) return http.Response('[{"id":10}]', 200);
      return http.Response.bytes([0xff, 0xd8, 0x10, 0xff, 0xd9], 200);
    });
    for (final check in ConnectionCheck.values) {
      expect(await check.check(client), isNull);
    }
  });

  test('A captive portal, an HTTP error and an empty catalog do not pass', () async {
    for (final check in ConnectionCheck.values) {
      expect(await check.check(MockClient((_) async => http.Response('<html>', 200))), 'Неверный ответ');
      expect(await check.check(MockClient((_) async => http.Response('', 503))), 'HTTP 503');
    }
    expect(
      await ConnectionCheck.catalog.check(MockClient((_) async => http.Response('[]', 200))),
      'Неверный ответ',
    );
  });

  test('Timeout aborts a GET even if the server already sent the headers', () async {
    final client = _Stalled();
    await expectLater(
      readResponse(client, Uri.parse('https://example.invalid/'), timeout: const Duration(milliseconds: 20)),
      throwsA(isA<TimeoutException>()),
    );
    await client.body.done.timeout(const Duration(seconds: 1));
    expect(client.aborted, isTrue);
  });
}
