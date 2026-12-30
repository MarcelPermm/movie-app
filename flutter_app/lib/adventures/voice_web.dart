import 'dart:js_interop';
import '../academy/models.dart';

@JS('speechSynthesis')
external _Synth? get _synth;

extension type _Synth(JSObject _) implements JSObject {
  external JSArray<_Voice> getVoices();
  external void speak(_Line line);
  external void cancel();
}

extension type _Voice(JSObject _) implements JSObject {
  external String get lang;
  external bool get localService;
}

@JS('SpeechSynthesisUtterance')
extension type _Line._(JSObject _) implements JSObject {
  external _Line(String text);
  external set lang(String value);
  external set voice(_Voice value);
  external set rate(double value);
}

Future<bool> speakLine(StudyLanguage language, String text) async {
  try {
    final service = _synth;
    if (service == null || text.trim().isEmpty) return false;
    final voice = service
        .getVoices()
        .toDart
        .where((v) => v.localService && v.lang.toLowerCase().split(RegExp('[-_]')).first == language.name)
        .firstOrNull;
    if (voice == null) return false;
    final line = _Line(text)
      ..voice = voice
      ..lang = voice.lang
      ..rate = .94;
    service.cancel();
    service.speak(line);
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> stopSpeech() async {
  try {
    _synth?.cancel();
  } catch (_) {
    // A browser without a speech service still supports the text version.
  }
}
