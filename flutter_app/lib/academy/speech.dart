import 'package:flutter/services.dart';
import 'models.dart';

const _channel = MethodChannel('monkey/academy/speech');

Future<bool> speakLine(StudyLanguage language, String text) async {
  try {
    return await _channel.invokeMethod<bool>('speak', [language.name, text]) ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

Future<void> stopSpeech() async {
  try {
    await _channel.invokeMethod<void>('stop');
  } on MissingPluginException {
    return;
  } on PlatformException {
    return;
  }
}
