import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'db.dart';
import 'settings.dart';

/// Cấu hình nhắc học (tách ra để tính toán và test dễ).
class ReminderPlan {
  final int startHour, startMinute, intervalMinutes, cutoffHour, cutoffMinute;
  final bool untilConfirmed;
  const ReminderPlan({
    this.startHour = 19,
    this.startMinute = 30,
    this.intervalMinutes = 10,
    this.untilConfirmed = true,
    this.cutoffHour = 23,
    this.cutoffMinute = 30,
  });

  factory ReminderPlan.fromSettings(Settings s) => ReminderPlan(
        startHour: s.startHour,
        startMinute: s.startMinute,
        intervalMinutes: s.intervalMinutes,
        untilConfirmed: s.untilConfirmed,
        cutoffHour: s.cutoffHour,
        cutoffMinute: s.cutoffMinute,
      );
}

/// Nhắc giờ học: đặt sẵn một chuỗi thông báo cách nhau N phút,
/// bắt đầu từ giờ học. Bấm "Bắt đầu học" thì huỷ chuỗi hôm nay
/// và đặt chuỗi cho ngày mai.
class ReminderService {
  @visibleForTesting
  ReminderService();
  static ReminderService instance = ReminderService();

  late final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  /// Android cho mỗi app tối đa 500 báo thức; giữ dưới mức đó.
  static const maxScheduled = 200;
  static const confirmPayload = 'confirm';

  /// Số thông báo đang được đặt (để màn hình Cài đặt hiển thị).
  final scheduledCount = ValueNotifier<int?>(null);

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'study_reminder',
      'Nhắc giờ học',
      channelDescription: 'Nhắc học tiếng Anh, lặp lại cho đến khi bạn xác nhận',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  Future<void> init(void Function(String? payload) onTap) async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('Không lấy được múi giờ, dùng Asia/Bangkok: $e');
      tz.setLocalLocation(tz.getLocation('Asia/Bangkok'));
    }
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) => onTap(r.payload),
    );
  }

  /// App được mở bằng cách bấm vào thông báo?
  Future<bool> launchedFromNotification() async {
    final d = await plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false;
  }

  Future<void> requestPermissions() async {
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
  }

  /// Tính các mốc nhắc. Hàm thuần, không gọi plugin.
  static List<tz.TZDateTime> planTimes({
    required tz.TZDateTime now,
    required bool doneToday,
    required ReminderPlan plan,
  }) {
    final loc = now.location;
    tz.TZDateTime at(tz.TZDateTime d, int h, int m) =>
        tz.TZDateTime(loc, d.year, d.month, d.day, h, m);
    tz.TZDateTime endFor(tz.TZDateTime start) {
      if (plan.untilConfirmed) return start.add(const Duration(days: 1));
      var end = at(start, plan.cutoffHour, plan.cutoffMinute);
      if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
      return end;
    }

    final step = Duration(minutes: plan.intervalMinutes);
    var start = at(now, plan.startHour, plan.startMinute);
    // Nếu giờ học hôm qua chưa hết khung nhắc (vd. chốt sau nửa đêm) thì vẫn tính.
    final yesterday = start.subtract(const Duration(days: 1));
    if (!plan.untilConfirmed && now.isBefore(endFor(yesterday)) && !doneToday) {
      start = yesterday;
    }
    if (doneToday || !now.isBefore(endFor(start))) {
      start = start.add(const Duration(days: 1));
    } else if (start.isBefore(now)) {
      // Đang trong khung nhắc mà chưa học: nhắc lại từ mốc kế tiếp.
      while (start.isBefore(now.add(const Duration(minutes: 1)))) {
        start = start.add(step);
      }
    }

    final times = <tz.TZDateTime>[];
    if (plan.untilConfirmed) {
      for (var t = start; times.length < maxScheduled; t = t.add(step)) {
        times.add(t);
      }
    } else {
      // Có giờ chốt: đặt sẵn nhiều ngày liền, phòng khi không mở app.
      var dayStart = start;
      for (var day = 0; day < 7 && times.length < maxScheduled; day++) {
        final base = at(dayStart, plan.startHour, plan.startMinute);
        final e = endFor(base);
        for (var t = dayStart; t.isBefore(e) && times.length < maxScheduled; t = t.add(step)) {
          times.add(t);
        }
        dayStart = base.add(const Duration(days: 1));
      }
    }
    return times;
  }

  Future<int>? _running;
  bool _again = false;

  /// Tính lại và đặt toàn bộ chuỗi nhắc. Chạy nền, không chặn giao diện;
  /// gọi nhiều lần liên tiếp thì chỉ chạy thêm một lần cuối.
  Future<int> reschedule() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    final f = _doReschedule().whenComplete(() {
      _running = null;
      if (_again) {
        _again = false;
        reschedule();
      }
    });
    _running = f;
    return f;
  }

  Future<int> _doReschedule() async {
    try {
      await plugin.cancelAll();
      final s = Settings.instance;
      if (!s.reminderEnabled) {
        scheduledCount.value = 0;
        return 0;
      }
      final now = tz.TZDateTime.now(tz.local);
      final times = planTimes(
        now: now,
        doneToday: await AppDb.instance.confirmedOn(DateTime.now()),
        plan: ReminderPlan.fromSettings(s),
      );
      final step = Duration(minutes: s.intervalMinutes);
      // Đặt theo từng nhóm 25 cái song song cho nhanh.
      for (var i = 0; i < times.length; i += 25) {
        final batch = <Future<void>>[];
        for (var j = i; j < i + 25 && j < times.length; j++) {
          final first = j == 0 || times[j].difference(times[j - 1]) > step;
          batch.add(plugin.zonedSchedule(
            id: j,
            scheduledDate: times[j],
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            title: first ? 'Đến giờ học tiếng Anh rồi! 📚' : 'Bạn chưa vào học đâu nhé ⏰',
            body: 'Mở app và bấm "Bắt đầu học" để tắt nhắc nhở.',
            payload: confirmPayload,
          ));
        }
        await Future.wait(batch);
      }
      scheduledCount.value = times.length;
      return times.length;
    } catch (e) {
      debugPrint('Lỗi đặt nhắc: $e');
      return 0;
    }
  }

  /// Gửi thử một thông báo ngay để kiểm tra.
  Future<void> testNow() => plugin.show(
        id: 999,
        title: 'Thông báo thử',
        body: 'Nếu bạn thấy cái này là thông báo đã hoạt động.',
        notificationDetails: _details,
        payload: confirmPayload,
      );
}
