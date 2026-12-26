import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/connection_check.dart';
import '../core/http_factory.dart';
import '../theme.dart';

Future<void> showConnectionDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _ConnectionDialog());

class _ConnectionDialog extends StatefulWidget {
  const _ConnectionDialog();

  @override
  State<_ConnectionDialog> createState() => _ConnectionDialogState();
}

class _ConnectionDialogState extends State<_ConnectionDialog> {
  final _results = <ConnectionCheck, String?>{};
  http.Client? _running;
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _running?.close();
    super.dispose();
  }

  Future<void> _run() async {
    final client = createHttpClient();
    setState(() {
      _results.clear();
      _running = client;
    });
    await refreshNetwork();
    if (!mounted) return;
    setState(() {});
    await Future.wait(
      ConnectionCheck.values.map((check) async {
        final message = await check.check(client);
        if (mounted) setState(() => _results[check] = message);
      }),
    );
    if (!mounted) return;
    client.close();
    setState(() => _running = null);
  }

  Future<void> _change(bool enabled) async {
    setState(() {
      _saving = true;
      _results.clear();
      _failed = false;
    });
    try {
      await setDirect(enabled);
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _running != null || _saving;
    final dim = TextStyle(fontSize: 13, color: AppColors.textDim, height: 1.4);
    return AlertDialog(
      backgroundColor: AppColors.sheet,
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text('Подключение', style: AppText.display(23)),
      content: SizedBox(
        width: 370,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (canChooseDirect)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Без прокси', style: TextStyle(fontWeight: FontWeight.w600)),
                value: useDirect,
                onChanged: busy ? null : _change,
              ),
            if (_failed) Text('Не удалось сохранить настройку', style: TextStyle(color: AppColors.red)),
            Text(
              kIsWeb
                  ? 'Сетью управляет браузер.'
                  : useDirect
                  ? 'Приложение игнорирует HTTP-прокси. VPN и настройки Windows не меняются.'
                  : activeProxy != null
                  ? 'Обнаружен HTTP-прокси. Если он недоступен, приложение попробует подключиться напрямую.'
                  : 'Системный HTTP-прокси не обнаружен.',
              style: dim,
            ),
            const SizedBox(height: 14),
            for (final check in ConnectionCheck.values) _row(check),
            const SizedBox(height: 14),
            Text(_hint, style: dim),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть')),
        FilledButton(
          onPressed: busy ? null : _run,
          child: Text(_results.isEmpty ? 'Проверить' : 'Повторить'),
        ),
      ],
    );
  }

  String get _hint {
    if (_running != null) return 'Первый ответ сервера может занять до минуты.';
    if (_results.isEmpty) {
      return 'Проверка без данных аккаунта. Внешние видеоплееры используют своё подключение.';
    }
    if (_results[ConnectionCheck.server] != null) {
      return 'Не удалось проверить сервер приложения. Проверьте сеть и повторите попытку.';
    }
    if (_results[ConnectionCheck.catalog] != null || _results[ConnectionCheck.image] != null) {
      return 'Сервер доступен, но часть данных TMDB не загрузилась. Повторите проверку позже.';
    }
    return 'Сервер, каталог и постер доступны. Если не запускается видео, смените источник в плеере.';
  }

  Widget _row(ConnectionCheck check) {
    final done = _results.containsKey(check);
    final message = _results[check];
    final color = !done
        ? AppColors.textDim
        : message == null
        ? AppColors.green
        : AppColors.red;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(child: Text(check.label, style: const TextStyle(fontSize: 14))),
          const SizedBox(width: 10),
          if (!done && _running != null)
            const SizedBox.square(dimension: 15, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Expanded(
              child: Text(
                !done ? '—' : message ?? 'Доступен',
                textAlign: TextAlign.end,
                style: TextStyle(color: color, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}
