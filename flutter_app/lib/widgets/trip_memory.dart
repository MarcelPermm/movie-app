import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../theme.dart';

/// A deliberate, device-only keepsake. The itinerary itself never reads
/// diary content or even advertises the existence of a private note.
class TripMemory extends StatelessWidget {
  const TripMemory({super.key, required this.tripId, required this.day});
  final int tripId;
  final String day;
  @override
  Widget build(BuildContext context) {
    final uid = LocalStore.activeOwner;
    if (uid == null || tripId <= -1000000000) return const SizedBox.shrink();
    return Semantics(
      container: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: ListTile(
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => _MemoryPage(uid: uid, trip: tripId, date: day),
          ),
          leading: Icon(Icons.mark_email_unread_outlined, color: AppColors.gold),
          title: const Text('Открытка дня'),
          subtitle: Text('Личная заметка на этом устройстве', style: TextStyle(fontSize: 13, color: AppColors.textDim)),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
    );
  }
}

class _MemoryPage extends StatefulWidget {
  const _MemoryPage({required this.uid, required this.trip, required this.date});
  final int uid, trip;
  final String date;
  @override
  State<_MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<_MemoryPage> with WidgetsBindingObserver {
  String get storage => 'tripMemories::u${widget.uid}';
  String get prefix => '${widget.trip}/';
  String get slot => '$prefix${widget.date}';
  Map<String, dynamic> get rows => LocalStore.readMap(storage) ?? {};
  late final editor = TextEditingController(
    text: switch (rows[slot]) {
      String value => value,
      _ => '',
    },
  );
  bool busy = false, archive = false, covered = false, confirm = false;
  String? status;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocalStore.ownerChanged.addListener(ownerChanged);
  }

  void ownerChanged() {
    if (mounted && widget.uid != LocalStore.activeOwner) setState(() => covered = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (mounted) setState(() => covered = true);
    }
  }

  @override
  void dispose() {
    LocalStore.ownerChanged.removeListener(ownerChanged);
    WidgetsBinding.instance.removeObserver(this);
    editor.dispose();
    super.dispose();
  }

  String label(String date) => date.split('-').reversed.join('.');
  Future<void> save({bool remove = false}) async {
    if (busy || widget.uid != LocalStore.activeOwner) return;
    final data = rows;
    if (remove) {
      data.remove(slot);
    } else {
      final note = editor.text.trim();
      if (note.isEmpty) {
        setState(() => status = 'Сначала напиши несколько слов');
        return;
      }
      data[slot] = note;
    }
    setState(() {
      busy = true;
      status = null;
    });
    try {
      await LocalStore.writeMap(storage, data, requireSuccess: true);
      if (mounted && widget.uid == LocalStore.activeOwner) Navigator.pop(context);
    } on Object {
      if (mounted) {
        setState(() {
          busy = false;
          status = 'Не удалось сохранить. Попробуй ещё раз.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (covered || widget.uid != LocalStore.activeOwner) {
      return AlertDialog(
        title: const Text('Открытка скрыта'),
        actions: [
          const CloseButton(),
          if (widget.uid == LocalStore.activeOwner)
            TextButton(onPressed: () => setState(() => covered = false), child: const Text('Показать')),
        ],
      );
    }
    final data = rows;
    final dates = data.keys.where((k) => k.startsWith(prefix) && data[k] is String).toList()..sort();
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(archive ? 'Открытки поездки' : 'Открытка дня', style: AppText.display(23, height: 1.3)),
                  ),
                  CloseButton(onPressed: busy ? null : () => Navigator.pop(context)),
                ],
              ),
              Text(
                'Только здесь, без синхронизации. Если очистить данные приложения, открытки исчезнут.',
                style: TextStyle(color: AppColors.textDim, fontSize: 13),
              ),
              const SizedBox(height: 16),
              if (archive) ...[
                for (final key in dates) ...[
                  Text(label(key.substring(prefix.length)), style: kEyebrowStyle),
                  const SizedBox(height: 5),
                  SelectableText(data[key] as String),
                  const SizedBox(height: 20),
                ],
                OutlinedButton(onPressed: () => setState(() => archive = false), child: const Text('К выбранному дню')),
              ] else ...[
                Text(label(widget.date), style: kEyebrowStyle),
                const SizedBox(height: 8),
                TextField(
                  controller: editor,
                  readOnly: busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 500,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(hintText: 'Что хочется запомнить?'),
                ),
                if (status != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(status!, style: TextStyle(color: AppColors.red)),
                  ),
                if (confirm) ...[
                  const Text('Удалить открытку за этот день?'),
                  TextButton(
                    onPressed: busy ? null : () => save(remove: true),
                    child: Text('Да, удалить', style: TextStyle(color: AppColors.red)),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : () => setState(() => confirm = false),
                    child: const Text('Оставить'),
                  ),
                ] else ...[
                  FilledButton(onPressed: busy ? null : save, child: const Text('Сохранить открытку')),
                  if (dates.isNotEmpty)
                    TextButton(
                      onPressed: busy ? null : () => setState(() => archive = true),
                      child: const Text('Все открытки поездки'),
                    ),
                  if (data[slot] is String)
                    TextButton(
                      onPressed: busy ? null : () => setState(() => confirm = true),
                      child: const Text('Удалить открытку'),
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
