/// Создание HTTP-клиента под текущую платформу.
///
/// В вебе запросы идут через сам браузер, и настраивать там нечего.
/// На остальных платформах клиент нужно подкрутить — см. http_factory_io.dart.
library;

import 'dart:async';

import 'package:http/http.dart' as http;

import 'config.dart';

export 'http_factory_io.dart' if (dart.library.js_interop) 'http_factory_web.dart';

/// Ограничиваем полное чтение GET, в том числе зависшую загрузку после
/// получения заголовков. Изменяющие запросы не повторяем из-за этого таймера.
Future<http.Response> readResponse(http.Client client, Uri uri, {Duration timeout = Config.requestTimeout}) {
  final abort = Completer<void>();
  final request = http.AbortableRequest('GET', uri, abortTrigger: abort.future);
  return client
      .send(request)
      .then(http.Response.fromStream)
      .timeout(
        timeout,
        onTimeout: () {
          abort.complete();
          throw TimeoutException('GET', timeout);
        },
      );
}
