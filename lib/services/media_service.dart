import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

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

  Future<void>? _ready;
  bool _ttsSpeaking = false;

  /// Khởi tạo giọng đọc một lần. Các lệnh đọc đều chờ bước này xong,
  /// vì Android bỏ qua lệnh đọc gửi tới trước khi engine sẵn sàng.
  Future<void> init() => _ready ??= _init();

  Future<void> _init() async {
    try {
      tts.setStartHandler(() => _ttsSpeaking = true);
      tts.setCompletionHandler(() => _finished(true));
      tts.setCancelHandler(() => _finished(false));
      tts.setErrorHandler((_) => _finished(false));
      await tts.awaitSpeakCompletion(false);
      await tts.setQueueMode(
        0,
      ); // đọc câu mới thì ngắt câu cũ, không cần stop()
      for (final lang in ['en-US', 'en-GB', 'en']) {
        final ok = await tts.isLanguageAvailable(lang);
        if (ok == true || ok == 1) {
          await tts.setLanguage(lang);
          break;
        }
      }
      await tts.setSpeechRate(0.42); // chậm cho người mới học
      await _player.setReleaseMode(ReleaseMode.stop);
    } catch (e) {
      debugPrint('Khởi tạo giọng đọc lỗi: $e');
    }
  }

  /// Lấy IPA + link âm thanh (Free Dictionary API) và ảnh (Pixabay, nếu có key).
  /// Kết quả được lưu lại để lần sau không cần mạng.
  Future<void> ensureMedia(Word w) async {
    var changed = false;
    if (w.ipa == null) {
      try {
        final r = await http
            .get(
              Uri.parse(
                'https://api.dictionaryapi.dev/api/v2/entries/en/${Uri.encodeComponent(w.word)}',
              ),
            )
            .timeout(const Duration(seconds: 8));
        if (r.statusCode == 200) {
          final entries = jsonDecode(r.body) as List<dynamic>;
          for (final e in entries) {
            for (final ph in (e['phonetics'] as List<dynamic>? ?? [])) {
              final text = ph['text'] as String?;
              var audio = ph['audio'] as String?;
              if (audio != null && audio.startsWith('//')) {
                audio = 'https:$audio';
              }
              if (w.ipa == null && text != null && text.isNotEmpty) {
                w.ipa = text;
              }
              // Ưu tiên giọng Mỹ (-us.mp3)
              if (audio != null && audio.isNotEmpty) {
                if (w.audioUrl == null || audio.contains('-us.')) {
                  w.audioUrl = audio;
                }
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
          final r = await http.get(
            Uri.parse(
              'https://pixabay.com/api/?key=$key&q=${Uri.encodeComponent(w.word)}'
              '&image_type=illustration&safesearch=true&per_page=3&lang=en',
            ),
          );
          if (r.statusCode == 200) {
            final hits = jsonDecode(r.body)['hits'] as List<dynamic>;
            w.imageUrl = hits.isEmpty
                ? ''
                : hits.first['webformatURL'] as String;
            changed = true;
          }
        } catch (e) {
          debugPrint('Pixabay lỗi: $e');
        }
      }
    }
    if (changed) await AppDb.instance.saveWordMedia(w);
  }

  /// File âm thanh của từ, tải một lần rồi lưu trong máy.
  Future<File?> _audioFile(Word w) async {
    final url = w.audioUrl;
    if (url == null || url.isEmpty) return null;
    try {
      final dir = Directory(
        '${(await getApplicationCacheDirectory()).path}/audio',
      );
      final f = File('${dir.path}/${w.id}.mp3');
      if (await f.exists() && await f.length() > 1000) return f;
      final r = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 6));
      if (r.statusCode != 200 || r.bodyBytes.length < 1000) return null;
      await dir.create(recursive: true);
      await f.writeAsBytes(r.bodyBytes, flush: true);
      return f;
    } catch (e) {
      debugPrint('Không tải được audio ${w.word}: $e');
      return null;
    }
  }

  /// Phát âm một từ: ưu tiên giọng người thật (file lưu trong máy),
  /// lỗi hoặc không có thì dùng giọng máy đọc. Lần nào bấm cũng có tiếng.
  Future<void> playWord(Word w) async {
    await init();
    final file = await _audioFile(w);
    if (file != null) {
      try {
        if (_ttsSpeaking) await tts.stop();
        await _player.stop();
        await _player
            .play(DeviceFileSource(file.path))
            .timeout(const Duration(seconds: 3));
        return;
      } catch (e) {
        debugPrint('Không phát được audio, dùng giọng máy: $e');
        // File hỏng thì xoá để lần sau tải lại.
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    await speak(w.word);
  }

  /// Đọc to [text]. Không chờ đọc xong, để giao diện không bị khựng.
  Future<void> speak(String text) async {
    await init();
    await _player.stop();
    unawaited(
      tts.speak(text).catchError((Object e) {
        debugPrint('TTS lỗi: $e');
      }),
    );
  }

  Completer<bool>? _waiting;
  void _finished(bool done) {
    _ttsSpeaking = false;
    final w = _waiting;
    _waiting = null;
    if (w != null && !w.isCompleted) w.complete(done);
  }

  /// Đọc [text] và chờ đọc xong. Trả về false nếu bị dừng giữa chừng.
  /// [rate]: tốc độ đọc (mặc định 0.42, chậm cho người mới).
  Future<bool> speakAndWait(String text, {double rate = 0.42}) async {
    await init();
    await _player.stop();
    _finished(false); // huỷ lượt chờ cũ (nếu có)
    final c = _waiting = Completer<bool>();
    try {
      await tts.setSpeechRate(rate);
      await tts.speak(text);
    } catch (e) {
      debugPrint('TTS lỗi: $e');
      _finished(false);
    }
    // Phòng khi engine không báo xong: ước lượng ~ 12 ký tự / giây.
    final limit = Duration(seconds: 5 + text.length ~/ 6);
    final done = await c.future.timeout(limit, onTimeout: () => true);
    await tts.setSpeechRate(0.42);
    return done;
  }

  Future<void> stop() async {
    if (_ttsSpeaking || _waiting != null) await tts.stop();
    _finished(false);
    await _player.stop();
  }
}
