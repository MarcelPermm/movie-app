import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'http_factory.dart';

/// Только общедоступные данные. Запросы не проходят через ApiClient,
/// который добавляет к адресу идентификатор пользователя.
enum ConnectionCheck {
  server('Сервер Monkey', '/ping'),
  catalog('Каталог TMDB', '/genres?media_type=tv'),
  image('Постер TMDB', '/img/w342/1XS1oqL89opfnbLl8WnZY1O1uJx.jpg');

  final String label;
  final String path;
  const ConnectionCheck(this.label, this.path);

  Future<String?> check(http.Client client) async {
    try {
      final response = await readResponse(client, Uri.parse('${Config.apiBaseUrl}$path'));
      if (response.statusCode != 200) return 'HTTP ${response.statusCode}';
      final bytes = response.bodyBytes;
      final valid = switch (this) {
        server => switch (jsonDecode(utf8.decode(bytes))) {
          {'ok': true} => true,
          _ => false,
        },
        catalog => switch (jsonDecode(utf8.decode(bytes))) {
          [{'id': int _}, ...] => true,
          _ => false,
        },
        image => bytes.length > 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes.last == 0xd9,
      };
      return valid ? null : 'Неверный ответ';
    } on TimeoutException {
      return 'Таймаут';
    } on FormatException {
      return 'Неверный ответ';
    } catch (_) {
      return 'Нет связи';
    }
  }
}
