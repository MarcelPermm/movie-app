import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ChatFailure implements Exception {
  const ChatFailure(this.message);
  final String message;
}

typedef ChatTransport = http.Client Function();

enum ChatService {
  vireonix('Vireonix', 'https://vireonix.ai/v1/chat/completions', 'auto', 'https://vireonix.ai/privacy'),
  openRouter(
    'OpenRouter',
    'https://openrouter.ai/api/v1/chat/completions',
    'openrouter/free',
    'https://openrouter.ai/privacy',
  );

  const ChatService(this.title, this.url, this.model, this.privacy);
  final String title, url, model, privacy;
}

/// No application credentials. No provider fallback, no redirects.
/// Optional OpenRouter token lives only for the duration of the conversation.
class ChatGateway {
  final ChatService service;
  final String _token;
  final ChatTransport _open;
  final _clients = <http.Client>{};
  bool _closed = false;

  ChatGateway(this.service, {String token = '', ChatTransport transport = http.Client.new})
    : _token = service == ChatService.openRouter ? token.trim() : '',
      _open = transport {
    if (service == ChatService.openRouter &&
        (_token.isEmpty || _token.length > 512 || RegExp(r'[^!-~]').hasMatch(_token))) {
      throw const ChatFailure('Проверьте ключ OpenRouter.');
    }
  }

  Future<Map> request(Map<String, dynamic> body, {Duration timeout = const Duration(seconds: 60)}) async {
    if (_closed) throw const ChatFailure('Диалог закрыт.');
    final client = _open();
    _clients.add(client);
    final request = http.Request('POST', Uri.parse(service.url))
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        'Content-Type': 'application/json; charset=utf-8',
        if (service == ChatService.openRouter) 'Authorization': 'Bearer $_token',
      })
      ..bodyBytes = utf8.encode(jsonEncode(body));
    Future<Map> read() async {
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw ChatFailure(switch (response.statusCode) {
          401 || 403 =>
            service == ChatService.openRouter
                ? 'Проверьте ключ и доступ к OpenRouter.'
                : 'Сервис недоступен из этой сети.',
          429 => 'Лимит запросов. Попробуйте позже.',
          _ => 'Сервис не ответил. Повторите позже.',
        });
      }
      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > 1024 * 1024) throw const FormatException();
        bytes.addAll(chunk);
      }
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map) throw const FormatException();
      return json;
    }

    try {
      return await read().timeout(timeout);
    } on ChatFailure {
      rethrow;
    } on TimeoutException {
      throw const ChatFailure('Время ожидания истекло. Попробуйте ещё раз.');
    } on FormatException {
      throw const ChatFailure('Не удалось разобрать ответ сервиса.');
    } catch (_) {
      throw ChatFailure('Нет связи с ${service.title}. Проверьте подключение к интернету.');
    } finally {
      _clients.remove(client);
      client.close();
    }
  }

  void cancel() {
    for (final client in _clients) {
      client.close();
    }
    _clients.clear();
  }

  void close() {
    _closed = true;
    cancel();
  }
}
