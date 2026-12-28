/// В вебе обёртка не нужна: WebView здесь и есть iframe на странице приложения.
class PlayerHost {
  static Future<String?> unresolvedHost(String embedUrl) async => null;
  static Future<String?> pageUrl(String embedUrl) async => null;
}
