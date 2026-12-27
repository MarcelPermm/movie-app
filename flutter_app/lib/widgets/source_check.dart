import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../core/player_page.dart';
import '../theme.dart';

/// Only fetch the headers of a sample page. Never follow an arbitrary redirect,
/// pass an account id or disclose the current movie to an unselected provider.
Future<String> checkPlayerSource(String key, http.Client client) async {
  try {
    var uri = Uri.parse(Config.embedUrl(key, 'movie', 603));
    for (int hop = 0; hop < 2; hop++) {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Referer'] = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? '${Uri.parse(androidPlayerBase).origin}/' : 'http://127.0.0.1/';
      final res = await client.send(request).timeout(const Duration(seconds: 7));
      await res.stream.listen((_) {}).cancel();
      if (res.statusCode >= 200 && res.statusCode < 300) return 'Страница доступна';
      if (res.statusCode == 403) return 'Сайт отклонил проверку · 403';
      if (const {301, 302, 303, 307, 308}.contains(res.statusCode) && res.headers['location'] != null) {
        final next = uri.resolve(res.headers['location']!);
        if (next.scheme != 'https' ||
            next.userInfo.isNotEmpty ||
            next.port != 443 ||
            !(next.host == uri.host || key == 'videasy' && next.host == 'player.videasy.to')) {
          return 'Переход на другой адрес';
        }
        uri = next;
        continue;
      }
      return 'HTTP ${res.statusCode}';
    }
    return 'Цепочка переадресаций';
  } on TimeoutException {
    return 'Долгий ответ сайта';
  } on http.ClientException catch (e) {
    if(RegExp('certificate|handshake|ssl|tls',caseSensitive:false).hasMatch(e.message)){
      return 'Ошибка сертификата · TLS';
    }
    if (RegExp(
      'host lookup|no such host|could not resolve|name or service not known',
      caseSensitive: false,
    ).hasMatch(e.message)) {
      return 'Адрес не найден · DNS';
    }
    return 'Нет связи с сайтом';
  } catch (e) {
    if(RegExp('certificate|handshake|ssl|tls',caseSensitive:false).hasMatch(e.toString())){
      return 'Ошибка сертификата · TLS';
    }
    return 'Не удалось проверить';
  }
}

class SourceCheck extends StatefulWidget {
  const SourceCheck({super.key});
  @override
  State<SourceCheck> createState() => _SourceCheckState();
}

class _SourceCheckState extends State<SourceCheck> {
  final clients = <String, http.Client>{};
  final results = <String, String>{};
  @override
  void initState() {
    super.initState();
    for (final key in Config.watchSources.keys) {
      run(key);
    }
  }

  Future<void> run(String key) async {
    final client = clients[key] = http.Client();
    final status = await checkPlayerSource(key, client);
    clients.remove(key)?.close();
    if (mounted) setState(() => results[key] = status);
  }

  @override
  void dispose() {
    for (final c in clients.values) {
      c.close();
    }
    clients.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    backgroundColor: AppColors.sheet,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Источники видео', style: AppText.display(22, height: 1.2))),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Закрыть',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'Проверяем доступ к тестовой странице в этой сети. Отдельное видео может вести себя иначе. Нажмите на источник, чтобы открыть его.',
              style: TextStyle(color: AppColors.textDim),
            ),
            for (final entry in Config.watchSources.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                subtitle: Text(
                  results[entry.key] ?? 'Проверяем…',
                  style: TextStyle(
                    color: results[entry.key] == 'Страница доступна' ? AppColors.green : AppColors.textDim,
                  ),
                ),
                trailing: const Icon(Icons.play_circle_outline),
                onTap: () => Navigator.pop(context, entry.key),
              ),
          ],
        ),
      ),
    ),
  );
}
