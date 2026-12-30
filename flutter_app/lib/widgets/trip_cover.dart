import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import '../core/organizer.dart';
import '../core/local_store.dart';
import '../models/trip.dart';

String _photoKey(int id) => 'localPostcard-$id::u${Organizer.user}';
String? coverType(int? id) {
  final value = Organizer.travel['cover-$id'];
  return value is String ? value : null;
}
MemoryImage? tripPhoto(int? id) {
  if (id == null || Organizer.user == null) return null;
  final bytes = LocalStore.readMap(_photoKey(id))?['image'];
  if (bytes is! String) return null;
  try {
    return MemoryImage(base64Decode(bytes));
  } catch (_) {
    return null;
  }
}

Future<void> chooseCover(BuildContext context, Trip trip) async {
  final user = Organizer.user;
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final option in ['По названию', 'Горы', 'Вечер', 'Рассвет', 'Моё фото'])
            ListTile(
              title: Text(option),
              leading: Icon(option == 'Моё фото' ? Icons.photo_camera_back_outlined : Icons.landscape_outlined),
              subtitle: option == 'Моё фото'
                  ? const Text('Только на этом устройстве. Фото не отправляется на сервер.')
                  : null,
              onTap: () => Navigator.pop(c, option),
            ),
        ],
      ),
    ),
  );
  if (pick == null || user == null || user != Organizer.user) return;
  try {
    if (pick == 'Моё фото') {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Фото',
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
            mimeTypes: ['image/png', 'image/jpeg', 'image/webp'],
          ),
        ],
      );
      if (file == null || user != Organizer.user) return;
      if (await file.length() > 25 * 1024 * 1024) throw const FormatException();
      final codec = await ui.instantiateImageCodec(await file.readAsBytes(), targetWidth: 640, allowUpscaling: false);
      try {
        final frame = await codec.getNextFrame();
        try {
          final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);
          if (bytes == null || bytes.lengthInBytes > 1500000) throw const FormatException();
          if (user != Organizer.user) return;
          await LocalStore.writeMap(_photoKey(trip.id), {
            'image': base64Encode(bytes.buffer.asUint8List()),
          }, requireSuccess: true);
          Organizer.change.value++;
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } else {
      await LocalStore.remove(_photoKey(trip.id));
      if (user == Organizer.user) await Organizer.set('cover-${trip.id}', pick == 'По названию' ? null : pick);
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Не удалось прочитать фото. Выбери JPEG или PNG поменьше.')));
    }
  }
}
