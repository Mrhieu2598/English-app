import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Ghi âm ngắn (file WAV 16 kHz) để AI chấm phát âm.
class VoiceRecorder {
  @visibleForTesting
  VoiceRecorder();
  static VoiceRecorder instance = VoiceRecorder();

  late final AudioRecorder _rec = AudioRecorder();
  String? _path;

  Future<bool> start() async {
    try {
      if (!await _rec.hasPermission()) return false;
      final dir = await getTemporaryDirectory();
      _path = '${dir.path}/pronounce.wav';
      await _rec.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
          noiseSuppress: true,
          androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition),
        ),
        path: _path!,
      );
      return true;
    } catch (e) {
      debugPrint('Không ghi âm được: $e');
      return false;
    }
  }

  /// Dừng ghi và trả về nội dung file WAV (null nếu lỗi).
  Future<Uint8List?> stop() async {
    try {
      final p = await _rec.stop() ?? _path;
      if (p == null) return null;
      final bytes = await File(p).readAsBytes();
      return bytes.length > 2000 ? bytes : null; // quá ngắn = không có tiếng
    } catch (e) {
      debugPrint('Lỗi dừng ghi âm: $e');
      return null;
    }
  }

  Future<void> cancel() async {
    try {
      await _rec.cancel();
    } catch (_) {}
  }
}
