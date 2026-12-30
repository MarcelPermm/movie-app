import 'dart:convert';
import 'dart:ui' as ui;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import '../core/local_store.dart';
import '../core/trip_aliases.dart';

enum WalletKind {
  ticket('Билет'),
  reservation('Бронь'),
  place('Место');

  const WalletKind(this.label);
  final String label;
}

class WalletItem {
  final String id, title, note;
  final String? image;
  final WalletKind kind;
  final bool pinned;

  const WalletItem(
    this.id,
    this.title, {
    this.note = '',
    this.kind = WalletKind.ticket,
    this.image,
    this.pinned = false,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'kind': kind.name,
    if (note.isNotEmpty) 'note': note,
    if (image != null) 'image': image,
    if (pinned) 'pinned': true,
  };

  static WalletItem? parse(String id, dynamic data) {
    if (data is! Map || data['title'] is! String) return null;
    return WalletItem(
      id,
      data['title'],
      kind: WalletKind.values.where((k) => k.name == data['kind']).firstOrNull ?? WalletKind.ticket,
      note: data['note'] is String ? data['note'] : '',
      image: data['image'] is String && (data['image'] as String).length <= TripWallet.maxEncoded
          ? data['image']
          : null,
      pinned: data['pinned'] == true,
    );
  }
}

/// Separate storage per local profile. Neither organizer nor progress snapshot
/// may contain a wallet, even when a temporary trip is assigned a server ID.
class TripWallet {
  TripWallet(this.user, this.tripId);
  final int user, tripId;
  String get _key => 'tripWallet::u$user';
  String get _prefix => '${TripAliases.trip(user, tripId)}/';
  bool get available => LocalStore.ready && user == LocalStore.activeOwner;
  static const _bytes = 1024 * 1024;
  static const maxEncoded = ((_bytes + 2) ~/ 3) * 4;
  static const _limit = kIsWeb ? 1500000 : 6 * 1024 * 1024;
  static const _photos = kIsWeb ? 3 : 12;

  Map<String, dynamic> _read() {
    if (!available) throw const FormatException('Профиль изменился. Открой поездку заново.');
    return LocalStore.readMap(_key) ?? {};
  }

  List<WalletItem> items() {
    if (!available) return [];
    final prefix = _prefix;
    final items = _read().entries
        .where((e) => e.key.startsWith(prefix))
        .map((e) => WalletItem.parse(e.key.substring(prefix.length), e.value))
        .whereType<WalletItem>()
        .toList();
    return [...items.where((e) => e.pinned), ...items.where((e) => !e.pinned)];
  }

  int _remaining(Map<String, dynamic> data, String key) {
    var left = _limit, count = 0;
    for (final row in data.entries) {
      if (row.key == key || row.value is! Map) continue;
      final image = row.value['image'];
      if (image is String) {
        left -= image.length;
        count++;
      }
    }
    if (count >= _photos || left <= 0) {
      throw const FormatException('Лимит снимков исчерпан. Удали ненужный снимок или сохрани текст.');
    }
    return left;
  }

  Future<String> readImage(String itemId, XFile file) async {
    final room = _remaining(_read(), '$_prefix$itemId');
    final length = await file.length();
    if (length > _bytes) throw const FormatException('Снимок больше 1 МБ. Выбери меньший файл.');
    if ((length + 2) ~/ 3 * 4 > room) {
      throw const FormatException('Мало места для снимков. Выбери файл поменьше или удали старый снимок.');
    }
    if (length < 8) throw const FormatException('Выбери целый файл PNG или JPEG.');
    final bytes = await file.readAsBytes();
    if (bytes.length != length || !available) throw const FormatException('Снимок не загружен. Выбери файл заново.');
    if (!listEquals(bytes.sublist(0, 3), [255, 216, 255]) &&
        !listEquals(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10])) {
      throw const FormatException('Подходит снимок PNG или JPEG.');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width > 4096 || descriptor.height > 4096 || descriptor.width * descriptor.height > 8000000) {
          throw const FormatException('Снимок слишком большой. Максимум 8 Мп и 4096 пикселей по стороне.');
        }
        final codec = await descriptor.instantiateCodec(targetWidth: descriptor.width.clamp(1, 256));
        try {
          if (codec.frameCount != 1) throw const FormatException('Выбери неподвижный снимок.');
          (await codec.getNextFrame()).image.dispose();
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    return base64Encode(bytes);
  }

  Future<void> save(WalletItem item, {bool delete = false}) async {
    final data = _read();
    final key = '$_prefix${item.id}';
    if (delete) {
      data.remove(key);
    } else {
      if (item.title.trim().isEmpty) throw const FormatException('Укажи название.');
      if (item.image != null && (item.image!.length > maxEncoded || item.image!.length > _remaining(data, key))) {
        throw const FormatException('Недостаточно места для снимка. Удали старый снимок или сохрани текст.');
      }
      data[key] = item.toJson();
    }
    // Also cap text and metadata. A full store must still allow deletion.
    if (!delete && jsonEncode(data).length > _limit + 64000) {
      throw const FormatException('Мало места в билетах. Удали ненужные записи.');
    }
    await LocalStore.writeMap(_key, data, requireSuccess: true);
  }
}
