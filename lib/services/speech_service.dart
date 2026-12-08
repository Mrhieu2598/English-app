import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Nhận dạng giọng nói (dùng dịch vụ có sẵn của Android, miễn phí).
class SpeechService {
  @visibleForTesting
  SpeechService();
  static SpeechService instance = SpeechService();
  late final SpeechToText _stt = SpeechToText();
  bool _ready = false;

  bool get isListening => _stt.isListening;

  Future<bool> init() async {
    if (_ready) return true;
    _ready = await _stt.initialize();
    return _ready;
  }

  /// Bắt đầu nghe. [onText] nhận chữ nghe được (cả kết quả tạm),
    Future<bool> listen({
    required void Function(String text, bool isFinal) onText,
  }) async {
    if (!await init()) return false;
    await _stt.listen(
      onResult: (r) => onText(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        localeId: 'en_US',
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 5),
      ),
    );
    return true;
  }

  Future<void> stop() => _stt.stop();
}
