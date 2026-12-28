import 'dart:async';

import 'package:flutter/services.dart';

import 'catalog.dart';

/// A pending WebView2 download. No page-supplied path or credentials cross the
/// channel. Declining the sheet (or changing player) releases the deferral.
class BrowserVideo extends VideoChoice {
  BrowserVideo(this._channel, int? size) : super('Файл плеера', '', bytes: size);
  final MethodChannel _channel;
  final _destination = Completer<String?>();
  final _finished = Completer<bool>();
  void Function(int, int?)? _progress;
  bool get expired => _destination.isCompleted;

  Future<void> receive(String path, void Function(int, int?)? progress) async {
    if (expired) throw const FormatException('Снова выберите качество в плеере.');
    _progress = progress;
    _destination.complete(path);
    if (!await _finished.future) {
      throw const FormatException('Плеер прервал загрузку. Попробуйте ещё раз.');
    }
  }

  void cancel() {
    if (!expired) {
      _destination.complete(null);
    } else if (!_finished.isCompleted) {
      unawaited(_channel.invokeMethod<void>('cancel').catchError((_) {}));
    }
  }

  void _done(bool ok) {
    if (!_finished.isCompleted) _finished.complete(ok);
    _progress = null;
  }
}

class BrowserDownloads {
  final MethodChannel channel;
  final Future<void> Function(VideoChoice) offer;
  BrowserVideo? _pending;

  BrowserDownloads(Object viewId, this.offer) : channel = MethodChannel('monkey/movie-download/$viewId') {
    channel.setMethodCallHandler(handle);
  }

  Future<Object?> handle(MethodCall call) async {
    final data = call.arguments;
    switch (call.method) {
      case 'offer':
        if (_pending != null || data is! List || data.length != 3) return null;
        final mime = data[0].toString().toLowerCase().split(';').first.trim();
        final video = const {'video/mp4', 'video/webm', 'video/x-m4v'}.contains(mime);
        if (!video && !(data[1] == true && (mime.isEmpty || mime == 'application/octet-stream'))) return null;
        final size = data[2];
        final file = BrowserVideo(channel, size is int && size > 0 ? size : null);
        _pending = file;
        unawaited(
          Future.sync(() => offer(file)).catchError((_) {}).whenComplete(() {
            if (!file.expired) file.cancel();
          }),
        );
        final path = await file._destination.future;
        if (path == null && _pending == file) _pending = null;
        return path;
      case 'bytes':
        final current = _pending;
        if (current != null && data is int) current._progress?.call(data, current.bytes);
      case 'done':
        _pending?._done(data == true);
        _pending = null;
    }
    return null;
  }

  void dispose() {
    channel.setMethodCallHandler(null);
    _pending?.cancel();
    _pending?._done(false);
    _pending = null;
  }
}
