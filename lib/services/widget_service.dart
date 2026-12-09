import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'daily.dart';
import 'db.dart';
import 'settings.dart';

/// Dữ liệu cho widget "Từ của ngày" trên màn hình chính Android.
class WidgetService {
  @visibleForTesting
  WidgetService();
  static WidgetService instance = WidgetService();

  static const _provider = 'com.hieudm.english_app.WordWidgetProvider';
  static const _sep = '\u001F';

  /// Lưu từ của 14 ngày tới + chuỗi ngày học, rồi vẽ lại widget.
  Future<void> update() async {
    try {
      final db = AppDb.instance;
      final all = await db.allWords();
      if (all.isEmpty) return;
      final now = DateTime.now();
      String? first;
      for (var i = 0; i < 14; i++) {
        final day = now.add(Duration(days: i));
        final w = Daily.wordOfDay(all, day);
        final v = [w.word, w.meaningVi, w.exampleEn, w.emoji, w.ipa ?? ''].join(_sep);
        first ??= v;
        await HomeWidget.saveWidgetData<String>('wotd_${Daily.dayKey(day)}', v);
      }
      await HomeWidget.saveWidgetData<String>('wotd_last', first);
      await HomeWidget.saveWidgetData<String>('streak', '${await db.streak()}');
      final done = await db.confirmedOn(now);
      await HomeWidget.saveWidgetData<String>('done_day', done ? Daily.dayKey(now) : '');
      final s = Settings.instance;
      await HomeWidget.saveWidgetData<String>('study_time',
          '${s.startHour.toString().padLeft(2, '0')}:${s.startMinute.toString().padLeft(2, '0')}');
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
    } catch (e) {
      debugPrint('Không cập nhật được widget: $e');
    }
  }

  /// Nhận lần bấm widget (lúc mở app và khi app đang chạy).
  /// [onSpeak] được gọi với từ cần đọc khi bấm nút "Nghe".
  Future<void> listen(void Function(String word) onSpeak) async {
    void handle(Uri? uri) {
      if (uri == null) return;
      if (uri.host == 'speak') {
        final w = uri.queryParameters['word'];
        if (w != null && w.isNotEmpty) onSpeak(w);
      }
    }

    try {
      handle(await HomeWidget.initiallyLaunchedFromHomeWidget());
      HomeWidget.widgetClicked.listen(handle, onError: (_) {});
    } catch (e) {
      debugPrint('Widget: $e');
    }
  }

  /// Hỏi launcher để ghim widget ra màn hình chính (Android 8+).
  Future<bool> requestPin() async {
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(qualifiedAndroidName: _provider);
      return true;
    } catch (e) {
      return false;
    }
  }
}
