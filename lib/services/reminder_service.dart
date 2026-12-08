import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'db.dart';
import 'settings.dart';

/// Nhắc giờ học: đặt sẵn một chuỗi thông báo cách nhau N phút,
/// bắt đầu từ giờ học. Bấm "Bắt đầu học" thì huỷ chuỗi hôm nay
/// và đặt chuỗi cho ngày mai.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  final plugin = FlutterLocalNotificationsPlugin();

  /// Android cho mỗi app tối đa 500 báo thức; giữ dưới mức đó.
  static const maxScheduled = 200;
  static const confirmPayload = 'confirm';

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

  /// Tính lại và đặt toàn bộ chuỗi nhắc. Gọi mỗi lần mở app,
  /// sau khi xác nhận, và sau khi đổi cài đặt.
  Future<int> reschedule() async {
    await plugin.cancelAll();
    final s = Settings.instance;
    if (!s.reminderEnabled) return 0;

    final now = tz.TZDateTime.now(tz.local);
    var start = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, s.startHour, s.startMinute);
    var end = _endFor(start, s);

    // Hôm nay đã học, hoặc đã qua giờ chốt -> chuyển sang ngày mai.
    final doneToday = await AppDb.instance.confirmedOn(now);
    if (doneToday || !now.isBefore(end)) {
      start = start.add(const Duration(days: 1));
      end = _endFor(start, s);
    } else if (start.isBefore(now)) {
      // Đang trong khung nhắc mà chưa học: nhắc lại ngay từ mốc kế tiếp
      // (tối thiểu sau 1 phút).
      final step = Duration(minutes: s.intervalMinutes);
      while (start.isBefore(now.add(const Duration(minutes: 1)))) {
        start = start.add(step);
      }
    }

    // Danh sách các mốc nhắc.
    final step = Duration(minutes: s.intervalMinutes);
    final times = <tz.TZDateTime>[];
    if (s.untilConfirmed) {
      // Nhắc liên tục cho tới khi xác nhận (tối đa maxScheduled lần,
      // khoảng 33 giờ). Mỗi lần mở app chuỗi được đặt lại.
      for (var t = start; times.length < maxScheduled; t = t.add(step)) {
        times.add(t);
      }
    } else {
      // Có giờ chốt: đặt sẵn cho nhiều ngày liền, phòng khi không mở app.
      for (var day = 0; day < 7 && times.length < maxScheduled; day++) {
        var t = day == 0
            ? start
            : _at(start.add(Duration(days: day)), s.startHour, s.startMinute);
        final e = _endFor(_at(t, s.startHour, s.startMinute), s);
        for (; t.isBefore(e) && times.length < maxScheduled; t = t.add(step)) {
          times.add(t);
        }
      }
    }

    for (var i = 0; i < times.length; i++) {
      final first = i == 0 ||
          times[i].difference(times[i - 1]) > step; // mốc đầu của mỗi ngày
      await plugin.zonedSchedule(
        id: i,
        scheduledDate: times[i],
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: first ? 'Đến giờ học tiếng Anh rồi!' : 'Bạn chưa vào học đâu nhé',
        body: 'Mở app và bấm "Bắt đầu học" để tắt nhắc nhở.',
        payload: confirmPayload,
      );
    }
    debugPrint('Đã đặt ${times.length} thông báo, từ $start');
    return times.length;
  }

  tz.TZDateTime _at(tz.TZDateTime d, int h, int m) =>
      tz.TZDateTime(tz.local, d.year, d.month, d.day, h, m);

  /// Giờ chốt của ngày bắt đầu bằng [start] (chỉ dùng khi có giờ chốt).
  tz.TZDateTime _endFor(tz.TZDateTime start, Settings s) {
    if (s.untilConfirmed) return start.add(const Duration(days: 1));
    var end = _at(start, s.cutoffHour, s.cutoffMinute);
    if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
    return end;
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
