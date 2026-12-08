import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gemini_service.dart';

/// Cài đặt của app. API key lưu trong bộ nhớ an toàn, không nằm trong code.
class Settings {
  Settings._();
  static final Settings instance = Settings._();
  late SharedPreferences _p;
  final _secure = const FlutterSecureStorage();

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
  Future<void> setGeminiModel(String v) => _p.setString('geminiModel', v.trim());

  Future<String?> geminiKey() => _secure.read(key: 'geminiKey');
  Future<void> setGeminiKey(String v) => _secure.write(key: 'geminiKey', value: v.trim());
  Future<String?> pixabayKey() => _secure.read(key: 'pixabayKey');
  Future<void> setPixabayKey(String v) => _secure.write(key: 'pixabayKey', value: v.trim());
}
