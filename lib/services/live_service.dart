import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'settings.dart';

enum LiveState { idle, connecting, listening, aiSpeaking, error, ended }

/// Một sự kiện chữ trong buổi nói chuyện live (lời người học hoặc AI).
class LiveText {
  final String role; // 'user' | 'ai'
  final String text;
  /// true = nối tiếp vào câu đang nói; false = bắt đầu câu mới.
  final bool append;
  LiveText(this.role, this.text, this.append);
}

/// Nói chuyện trực tiếp bằng giọng với Gemini Live API (WebSocket).
/// Mic gửi âm thanh liên tục, AI tự nhận biết lúc bạn nói xong và trả lời
/// bằng giọng; app hiện chữ của cả hai bên.
class LiveSession {
  @visibleForTesting
  LiveSession();
  static LiveSession Function() create = LiveSession.new;

  static const models = [
    'gemini-3.8-live',
    'gemini-3.1-flash-live-preview',
    'gemini-2.5-flash-native-audio-preview-12-2025',
  ];
  static const _url =
      'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent';

  final state = ValueNotifier<LiveState>(LiveState.idle);
  final _texts = StreamController<LiveText>.broadcast();
  Stream<LiveText> get texts => _texts.stream;
  String? error;

  /// false (mặc định): tắt mic lúc AI đang nói để loa không lọt vào mic.
  /// true: cho phép nói chen ngang (nên dùng tai nghe).
  bool allowInterrupt = false;

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  late final AudioRecorder _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _micSub;
  bool _turnDone = true;
  bool _playerReady = false;
  String _lastRole = '';
  bool _closed = false;
  DateTime _playEnd = DateTime.now(); // ước lượng lúc phát xong âm thanh
  Timer? _doneTimer;

  Future<void> start({required String systemPrompt}) async {
    _closed = false;
    state.value = LiveState.connecting;
    final key = await Settings.instance.geminiKey();
    if (key == null || key.isEmpty) {
      return _fail('Chưa có Gemini API key. Vào Cài đặt để nhập key.');
    }
    if (!await _rec.hasPermission()) {
      return _fail('App chưa được phép dùng micro.');
    }
    String? lastErr;
    for (final model in {Settings.instance.liveModel, ...models}) {
      if (model.isEmpty || _closed) continue;
      final err = await _connect(key, model, systemPrompt);
      if (err == null) {
        if (model != Settings.instance.liveModel) {
          await Settings.instance.setLiveModel(model);
        }
        await _startAudio();
        return;
      }
      lastErr = err;
      debugPrint('Live model $model lỗi: $err');
    }
    _fail('Không kết nối được chế độ nói live. ${lastErr ?? ''}');
  }

  /// Kết nối và gửi cấu hình. Trả về null nếu thành công, ngược lại là lỗi.
  Future<String?> _connect(String key, String model, String systemPrompt) async {
    final ready = Completer<String?>();
    try {
      final ws = WebSocketChannel.connect(Uri.parse('$_url?key=$key'));
      await ws.ready.timeout(const Duration(seconds: 10));
      _ws = ws;
      _wsSub = ws.stream.listen(
        (msg) {
          final data = jsonDecode(msg is String ? msg : utf8.decode(msg as List<int>));
          if (data['setupComplete'] != null && !ready.isCompleted) ready.complete(null);
          _onServer(data as Map<String, dynamic>);
        },
        onDone: () {
          final reason = ws.closeReason ?? 'mất kết nối (${ws.closeCode})';
          if (!ready.isCompleted) {
            ready.complete(reason);
          } else if (!_closed) {
            _fail(ws.closeCode == 1000 || (ws.closeReason ?? '').contains('limit')
                ? 'Phiên nói đã hết thời gian. Bấm Bắt đầu để nói tiếp.'
                : 'Mất kết nối: $reason');
          }
        },
        onError: (Object e) {
          if (!ready.isCompleted) ready.complete('$e');
        },
      );
      ws.sink.add(jsonEncode({
        'setup': {
          'model': 'models/$model',
          'generationConfig': {
            'responseModalities': ['AUDIO'],
            'speechConfig': {
              'voiceConfig': {
                'prebuiltVoiceConfig': {'voiceName': 'Kore'}
              }
            },
          },
          'systemInstruction': {
            'parts': [
              {'text': systemPrompt}
            ]
          },
          'inputAudioTranscription': {},
          'outputAudioTranscription': {},
          'realtimeInputConfig': {
            'automaticActivityDetection': {
              // Người mới học hay ngập ngừng: chờ lâu hơn mới coi là nói xong.
              'silenceDurationMs': 1200,
            }
          },
        }
      }));
      final err = await ready.future.timeout(const Duration(seconds: 12),
          onTimeout: () => 'hết thời gian chờ');
      if (err != null) await _closeSocket();
      return err;
    } catch (e) {
      await _closeSocket();
      return '$e';
    }
  }

  Future<void> _startAudio() async {
    await FlutterPcmSound.setup(sampleRate: 24000, channelCount: 1);
    await FlutterPcmSound.setFeedThreshold(2400);
    FlutterPcmSound.setFeedCallback((remaining) {
      // Hết âm thanh trong hàng đợi và AI đã nói xong lượt -> tới lượt mình.
      if (remaining == 0 && _turnDone && state.value == LiveState.aiSpeaking) {
        state.value = LiveState.listening;
      }
    });
    _playerReady = true;
    final stream = await _rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
      echoCancel: true,
      noiseSuppress: true,
      autoGain: true,
      androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceCommunication),
    ));
    state.value = LiveState.listening;
    _micSub = stream.listen((chunk) {
      if (_ws == null) return;
      final muted = !allowInterrupt && state.value == LiveState.aiSpeaking;
      if (muted) return;
      _ws!.sink.add(jsonEncode({
        'realtimeInput': {
          'audio': {'data': base64Encode(chunk), 'mimeType': 'audio/pcm;rate=16000'}
        }
      }));
    });
  }

  void _onServer(Map<String, dynamic> data) {
    final sc = data['serverContent'] as Map<String, dynamic>?;
    if (sc == null) {
      if (data['goAway'] != null) {
        _texts.add(LiveText('ai', '(Phiên sắp hết thời gian)', false));
      }
      return;
    }
    final inT = (sc['inputTranscription'] as Map?)?['text'] as String?;
    if (inT != null && inT.isNotEmpty) _emit('user', inT);
    final outT = (sc['outputTranscription'] as Map?)?['text'] as String?;
    if (outT != null && outT.isNotEmpty) _emit('ai', outT);

    final parts = (sc['modelTurn'] as Map?)?['parts'] as List?;
    if (parts != null) {
      for (final p in parts) {
        final b64 = (p['inlineData'] as Map?)?['data'] as String?;
        if (b64 != null && _playerReady) {
          _turnDone = false;
          state.value = LiveState.aiSpeaking;
          final bytes = base64Decode(b64);
          FlutterPcmSound.feed(PcmArrayInt16(bytes: ByteData.sublistView(bytes)));
          // 24000 mẫu/giây x 2 byte -> thời lượng đoạn âm thanh.
          final dur = Duration(microseconds: bytes.length * 1000000 ~/ 48000);
          final now = DateTime.now();
          _playEnd = (_playEnd.isAfter(now) ? _playEnd : now).add(dur);
        }
      }
    }
    if (sc['interrupted'] == true) {
      // Mình nói chen ngang: bỏ phần AI chưa đọc.
      _doneTimer?.cancel();
      _playEnd = DateTime.now();
      _flushPlayer();
      _turnDone = true;
      state.value = LiveState.listening;
    }
    if (sc['turnComplete'] == true) {
      _turnDone = true;
      // Chờ phát hết phần âm thanh còn lại rồi mở mic cho mình nói.
      _doneTimer?.cancel();
      final wait = _playEnd.difference(DateTime.now()) + const Duration(milliseconds: 400);
      _doneTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
        if (_turnDone && state.value == LiveState.aiSpeaking) {
          state.value = LiveState.listening;
        }
      });
    }
  }

  void _emit(String role, String text) {
    final append = role == _lastRole;
    _lastRole = role;
    _texts.add(LiveText(role, text, append));
  }

  Future<void> _flushPlayer() async {
    try {
      await FlutterPcmSound.release();
      await FlutterPcmSound.setup(sampleRate: 24000, channelCount: 1);
      await FlutterPcmSound.setFeedThreshold(2400);
    } catch (_) {}
  }

  void _fail(String msg) {
    error = msg;
    state.value = LiveState.error;
    stop();
    state.value = LiveState.error;
  }

  Future<void> _closeSocket() async {
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _ws?.sink.close();
    } catch (_) {}
    _ws = null;
  }

  Future<void> stop() async {
    _closed = true;
    _doneTimer?.cancel();
    await _micSub?.cancel();
    _micSub = null;
    try {
      await _rec.stop();
    } catch (_) {}
    await _closeSocket();
    if (_playerReady) {
      _playerReady = false;
      try {
        FlutterPcmSound.setFeedCallback(null);
        await FlutterPcmSound.release();
      } catch (_) {}
    }
    if (state.value != LiveState.error) state.value = LiveState.ended;
  }

  Future<void> dispose() async {
    await stop();
    await _texts.close();
    _rec.dispose();
  }
}
