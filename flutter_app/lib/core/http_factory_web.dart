import 'package:http/http.dart' as http;

/// Сетевой слой веб-сборки.
///
/// В браузере запросами занимается сам движок: он выбирает адрес, держит
/// пул соединений, обрабатывает TLS и — что здесь важно — сам применяет
/// системные настройки прокси. Настраивать нам нечего и не нужно.

/// Заглушка ради общего интерфейса: в вебе готовить нечего.
Future<void> initNetwork() async {}
Future<void> refreshNetwork() async {}
bool get canChooseDirect => false;
bool get useDirect => false;
Future<void> setDirect(bool enabled) async {}

/// В вебе прокси не виден и не нужен.
String? get activeProxy => null;

http.Client createHttpClient() => http.Client();
