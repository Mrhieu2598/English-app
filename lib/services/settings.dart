import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gemini_service.dart';

/// Cài đặt của app. API key lưu trong bộ nhớ an toàn, không nằm trong code.
class Settings {
  Settings._();
  static final Settings instance = Settings._();
  late SharedPreferences _p;
  final _secure = const FlutterSecureStorage();

  /// Trong test: lưu key vào bộ nhớ thay vì secure storage.
  @visibleForTesting
  static Map<String, String>? fakeSecure;
  Future<String?> _read(String k) async =>
      fakeSecure != null ? fakeSecure![k] : _secure.read(key: k);
  Future<void> _write(String k, String v) async =>
      fakeSecure != null ? fakeSecure![k] = v : _secure.write(key: k, value: v);

  Future<void> load() async => _p = await SharedPreferences.getInstance();

  int get startHour => _p.getInt('startHour') ?? 19;
  int get startMinute => _p.getInt('startMinute') ?? 30;
  int get intervalMinutes => _p.getInt('intervalMinutes') ?? 10;

  /// true: nhắc mãi cho tới khi xác nhận. false: dừng ở giờ chốt.
  bool get untilConfirmed => _p.getBool('untilConfirmed') ?? true;
  int get cutoffHour => _p.getInt('cutoffHour') ?? 23;
  int get cutoffMinute => _p.getInt('cutoffMinute') ?? 30;
  bool get reminderEnabled => _p.getBool('reminderEnabled') ?? true;
  int get newWordsPerDay => _p.getInt('newWordsPerDay') ?? 10;

  Future<void> setStart(int h, int m) async {
    await _p.setInt('startHour', h);
    await _p.setInt('startMinute', m);
  }

  Future<void> setCutoff(int h, int m) async {
    await _p.setInt('cutoffHour', h);
    await _p.setInt('cutoffMinute', m);
  }

  Future<void> setUntilConfirmed(bool v) => _p.setBool('untilConfirmed', v);
  Future<void> setReminderEnabled(bool v) => _p.setBool('reminderEnabled', v);
  Future<void> setIntervalMinutes(int v) => _p.setInt('intervalMinutes', v);
  Future<void> setNewWordsPerDay(int v) => _p.setInt('newWordsPerDay', v);

  String get geminiModel =>
      _p.getString('geminiModel') ?? GeminiService.defaultModel;
  Future<void> setGeminiModel(String v) =>
      _p.setString('geminiModel', v.trim());

  /// Chế độ nói với AI: 'live' (nói trực tiếp) hoặc 'push' (bấm nói rồi gửi).
  String get chatMode => _p.getString('chatMode') ?? 'live';
  Future<void> setChatMode(String v) => _p.setString('chatMode', v);
  bool get liveAllowInterrupt => _p.getBool('liveAllowInterrupt') ?? false;
  Future<void> setLiveAllowInterrupt(bool v) =>
      _p.setBool('liveAllowInterrupt', v);

  String get liveModel => _p.getString('liveModel') ?? '';
  Future<void> setLiveModel(String v) => _p.setString('liveModel', v.trim());

  /// Trình độ TOEIC lúc bắt đầu và mục tiêu. levelChosen = đã chọn lần nào chưa.
  bool get levelChosen => _p.getBool('levelChosen') ?? false;
  int get toeicStart => _p.getInt('toeicStart') ?? 350;
  int get toeicTarget => _p.getInt('toeicTarget') ?? 750;
  int get stageIndex => _p.getInt('stageIndex') ?? 0;
  /// Tăng mỗi khi trình độ / chặng đổi, để các màn hình vẽ lại.
  final levelVersion = ValueNotifier<int>(0);
  Future<void> setStageIndex(int v) async {
    await _p.setInt('stageIndex', v);
    levelVersion.value++;
  }

  Future<void> setLevel(int start, int target) async {
    await _p.setInt('toeicStart', start);
    await _p.setInt('toeicTarget', target);
    await _p.setInt('stageIndex', 0);
    await _p.setBool('levelChosen', true);
    levelVersion.value++;
  }

  /// Kỷ lục từng game và trạng thái game hằng ngày.
  int bestScore(String game) => _p.getInt('best-$game') ?? 0;
  Future<bool> saveScore(String game, int score) async {
    if (score <= bestScore(game)) return false;
    await _p.setInt('best-$game', score);
    return true;
  }

  List<String> dailyGuesses(String day) => _p.getStringList('daily-$day') ?? const [];
  Future<void> setDailyGuesses(String day, List<String> g) => _p.setStringList('daily-$day', g);

  Future<String?> geminiKey() => _read('geminiKey');
  Future<void> setGeminiKey(String v) => _write('geminiKey', v.trim());
  Future<String?> pixabayKey() => _read('pixabayKey');
  Future<void> setPixabayKey(String v) => _write('pixabayKey', v.trim());
}
