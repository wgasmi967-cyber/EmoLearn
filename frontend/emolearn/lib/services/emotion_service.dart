import 'dart:async';

import 'package:flutter/services.dart';

class EmotionService {
  static const MethodChannel _method = MethodChannel('com.emolearn/emotion');
  static const EventChannel _events = EventChannel('com.emolearn/emotion_stream');

  static Stream<String>? _eventStream;

  /// Starts the emotion recording Python process on the native side.
  /// Returns true if the native side accepted the start command.
  static Future<bool> startRecording() async {
    try {
      final res = await _method.invokeMethod<bool>('startRecording');
      return res ?? false;
    } on PlatformException catch (e) {
      print('EmotionService.startRecording error: $e');
      return false;
    }
  }

  /// Stops the emotion recording process.
  static Future<bool> stopRecording() async {
    try {
      final res = await _method.invokeMethod<bool>('stopRecording');
      return res ?? false;
    } on PlatformException catch (e) {
      print('EmotionService.stopRecording error: $e');
      return false;
    }
  }

  /// Stream of stdout lines (as strings) emitted by the native Python process.
  static Stream<String> get events {
    _eventStream ??= _events
        .receiveBroadcastStream()
        .map((dynamic event) => event?.toString() ?? '');
    return _eventStream!;
  }
}
