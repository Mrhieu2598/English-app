import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import 'db.dart';
import 'settings.dart';

/// Phiên âm, âm thanh và hình minh hoạ cho từ vựng.
class MediaService {
  @visibleForTesting
  MediaService();
  static MediaService instance = MediaService();

  late final FlutterTts tts = FlutterTts();
  late final AudioPlayer _player = AudioPlayer();

  Future<void> init() async {
    await tts.setLanguage('en-US');
    await tts.setSpeechRate(0.42); // chậm cho người mới học
    await tts.awaitSpeakCompletion(false);
  }

  /// Lấy IPA + link âm thanh (Free Dictionary API) và ảnh (Pixabay, nếu có key).
  /// Kết quả được lưu lại để lần sau không cần mạng.
  Future<void> ensureMedia(Word w) async {
    var changed = false;
    if (w.ipa == null) {
      try {
        final r = await http
            .get(Uri.parse(
                'https://api.dictionaryapi.dev/api/v2/entries/en/${Uri.encodeComponent(w.word)}'))
            .timeout(const Duration(seconds: 8));
        if (r.statusCode == 200) {
          final entries = jsonDecode(r.body) as List<dynamic>;
          for (final e in entries) {
            for (final ph in (e['phonetics'] as List<dynamic>? ?? [])) {
              final text = ph['text'] as String?;
              final audio = ph['audio'] as String?;
              if (w.ipa == null && text != null && text.isNotEmpty) w.ipa = text;
              // Ưu tiên giọng Mỹ (-us.mp3)
              if (audio != null && audio.isNotEmpty) {
                if (w.audioUrl == null || audio.contains('-us.')) w.audioUrl = audio;
              }
            }
            w.ipa ??= e['phonetic'] as String?;
          }
        }
        w.ipa ??= ''; // đã thử, không có
        changed = true;
      } catch (e) {
        debugPrint('Từ điển lỗi: $e');
      }
    }
    if (w.imageUrl == null) {
      final key = await Settings.instance.pixabayKey();
      if (key != null && key.isNotEmpty) {
        try {
          final r = await http.get(Uri.parse(
              'https://pixabay.com/api/?key=$key&q=${Uri.encodeComponent(w.word)}'
              '&image_type=illustration&safesearch=true&per_page=3&lang=en'));
          if (r.statusCode == 200) {
            final hits = jsonDecode(r.body)['hits'] as List<dynamic>;
            w.imageUrl = hits.isEmpty ? '' : hits.first['webformatURL'] as String;
            changed = true;
          }
        } catch (e) {
          debugPrint('Pixabay lỗi: $e');
        }
      }
    }
    if (changed) await AppDb.instance.saveWordMedia(w);
  }

  /// Phát âm một từ: ưu tiên file âm thanh người thật, không có thì dùng TTS.
  Future<void> playWord(Word w) async {
    if (w.audioUrl != null && w.audioUrl!.isNotEmpty) {
      try {
        await _player.play(UrlSource(w.audioUrl!));
        return;
      } catch (e) {
        debugPrint('Không phát được audio, dùng TTS: $e');
      }
    }
    await speak(w.word);
  }

  /// Đọc to [text]. Không chờ đọc xong, để giao diện không bị khựng.
  Future<void> speak(String text) async {
    await tts.stop();
    unawaited(tts.speak(text));
  }

  Future<void> stop() async {
    await tts.stop();
    await _player.stop();
  }
}
