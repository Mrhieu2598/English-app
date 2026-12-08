import 'package:english_app/services/reminder_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  late tz.Location loc;
  setUpAll(() {
    tzdata.initializeTimeZones();
    loc = tz.getLocation('Asia/Bangkok');
  });
  tz.TZDateTime t(int d, int h, int m) => tz.TZDateTime(loc, 2026, 12, d, h, m);

  test('trước giờ học: nhắc từ 19:30, cách 10 phút, nhắc mãi', () {
    final times = ReminderService.planTimes(
        now: t(8, 10, 0), doneToday: false, plan: const ReminderPlan());
    expect(times.first, t(8, 19, 30));
    expect(times[1], t(8, 19, 40));
    expect(times.length, ReminderService.maxScheduled);
    expect(times.last.isAfter(t(9, 19, 30)), isTrue); // vẫn nhắc qua ngày hôm sau
  });

  test('đã học hôm nay: chuỗi bắt đầu từ 19:30 ngày mai', () {
    final times = ReminderService.planTimes(
        now: t(8, 20, 5), doneToday: true, plan: const ReminderPlan());
    expect(times.first, t(9, 19, 30));
  });

  test('đang trong giờ nhắc, chưa học: nhắc lại ở mốc kế tiếp', () {
    final times = ReminderService.planTimes(
        now: t(8, 20, 5), doneToday: false, plan: const ReminderPlan());
    expect(times.first, t(8, 20, 10));
    expect(times.first.isAfter(t(8, 20, 5)), isTrue);
  });

  test('sát mốc nhắc (còn dưới 1 phút) thì lùi sang mốc sau', () {
    final times = ReminderService.planTimes(
        now: tz.TZDateTime(loc, 2026, 12, 8, 20, 9, 30),
        doneToday: false,
        plan: const ReminderPlan());
    expect(times.first, t(8, 20, 20));
  });

  test('có giờ chốt 23:30: mỗi ngày 24 lần, đặt sẵn 7 ngày', () {
    final times = ReminderService.planTimes(
        now: t(8, 10, 0),
        doneToday: false,
        plan: const ReminderPlan(untilConfirmed: false));
    final day8 = times.where((x) => x.day == 8).toList();
    expect(day8.first, t(8, 19, 30));
    expect(day8.last, t(8, 23, 20));
    expect(day8.length, 24);
    expect(times.length, 24 * 7);
    expect(times.where((x) => x.hour < 19).isEmpty, isTrue);
  });

  test('qua giờ chốt: bắt đầu ngày mai', () {
    final times = ReminderService.planTimes(
        now: t(8, 23, 45),
        doneToday: false,
        plan: const ReminderPlan(untilConfirmed: false));
    expect(times.first, t(9, 19, 30));
  });

  test('giờ chốt sau nửa đêm vẫn nhắc tiếp lúc 0:15', () {
    final times = ReminderService.planTimes(
        now: t(9, 0, 15),
        doneToday: false,
        plan: const ReminderPlan(untilConfirmed: false, cutoffHour: 1, cutoffMinute: 0));
    expect(times.first, t(9, 0, 20));
  });

  test('khoảng nhắc 15 phút', () {
    final times = ReminderService.planTimes(
        now: t(8, 10, 0), doneToday: false, plan: const ReminderPlan(intervalMinutes: 15));
    expect(times[1].difference(times[0]), const Duration(minutes: 15));
  });
}
