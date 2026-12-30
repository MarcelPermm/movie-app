import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'local_store.dart';
import 'session.dart';

/// Account-scoped organizer settings and links. Media stays on device.
class Organizer {
  static final change = ValueNotifier<int>(0);
  static final watch = Listenable.merge([change, LocalStore.progressInstalled]);
  static int? get user => LocalStore.activeOwner;
  static Map<String, dynamic> get data =>
      user == null || !LocalStore.ready ? {} : LocalStore.readMap('organizer::u$user') ?? {};
  static final _tripIndex = Object();

  /// Travel readers never need a diary, even when they share a sync document.
  static Map<String, dynamic> get travel => LocalStore.organizerView(_tripIndex, (doc) {
    return Map<String, dynamic>.unmodifiable({
      for (final e in doc.entries)
        if (e.key == 'privacy' || e.key == 'tripPrivacy' ||
            e.key.startsWith('cover-') || e.key.startsWith('packing-') ||
            e.key.startsWith('stop-') || e.key.startsWith('stopDetails-'))
          e.key: e.value is Map ? Map.unmodifiable(e.value) : e.value,
    });
  });

  static Future<void> update(Map<String, dynamic> fields) async {
    final owner = user;
    if (owner == null || !LocalStore.ready) return;
    final doc = data
      ..addAll(fields)
      ..removeWhere((k, v) => v == null);
    await LocalStore.writeMap('organizer::u$owner', doc, requireSuccess: true);
    if (owner == user) change.value++;
  }

  static Future<void> set(String key, Object? value) => update({key: value});
  static const options = ['Кино', 'Задачи', 'Языки', 'Дневник', 'Книги', 'Игры', 'Приключения', 'Цели', 'Тетрадь', 'Желания', 'Обзор'];
  static List<String> pins(Map<String, dynamic> doc) {
    final list = doc['pins'];
    if (list is List && list.length == 2 && list[0] != list[1] && list.every(options.contains)) {
      return list.cast<String>();
    }
    return ['Кино', 'Языки'];
  }

  static bool get private => data['privacy'] == true;
  static const modes = ['Автоматически', 'План дня', 'Поездка', 'Урок', 'Кино'];
  static String get mode => modes.contains(data['focus']) ? data['focus'] as String : modes.first;
}

Future<void> customizeHome(BuildContext context) async {
  final owner = Organizer.user;
  final pins = List<String>.of(Organizer.pins(Organizer.data));
  var focus = Organizer.mode;
  var hide = Organizer.private;
  final save = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (_, change) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Настроить «Сегодня»', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              initialValue: focus,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'На первом месте'),
              items: [for (final v in Organizer.modes) DropdownMenuItem(value: v, child: Text(v))],
              onChanged: (v) => change(() => focus = v!),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Скрывать суммы на главной'),
              value: hide,
              onChanged: (v) => change(() => hide = v),
            ),
            const Divider(),
            const SizedBox(height: 8),
            const Text('Два раздела в меню телефона', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 5,
              children: [
                for (final label in Organizer.options)
                  FilterChip(
                    label: Text(label),
                    selected: pins.contains(label),
                    onSelected: (val) => change(() {
                      if (!val) {
                        pins.remove(label);
                      } else {
                        if (pins.length == 2) pins.removeAt(0);
                        pins.add(label);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Сегодня  ·  ${pins.join('  ·  ')}  ·  Деньги  ·  Ещё', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: pins.length != 2 ? null : () => Navigator.pop(sheet, true),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    ),
  );
  if (save == true && owner == Organizer.user) await Organizer.update({'pins': pins, 'focus': focus, 'privacy': hide});
}

/// Wait before deleting server records so undo never has to recreate IDs.
Future<bool> allowRemoval(BuildContext context, String title) async {
  final session = context.read<Session>(), user = session.userId;
  final notice = ScaffoldMessenger.of(context);
  notice.hideCurrentSnackBar();
  final reason = await notice
      .showSnackBar(
        SnackBar(
          content: Text('Удалить «$title»?', maxLines: 2, overflow: TextOverflow.ellipsis),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(label: 'Отменить', onPressed: () {}),
        ),
      )
      .closed;
  return reason == SnackBarClosedReason.timeout && context.mounted && session.userId == user;
}
