import 'package:flutter/foundation.dart';

import 'db.dart';
import 'settings.dart';

/// Đếm thời gian mở app (phút học mỗi ngày). Gọi [resume] khi app hiện lên,
/// [pause] khi app bị ẩn. Một lần mở tính tối đa 45 phút để không đếm lúc
/// quên tắt màn hình.
class ActivityTracker {
  ActivityTracker._();
  static final instance = ActivityTracker._();
  static const maxSpan = Duration(minutes: 45);
  DateTime? _since;

  void resume() => _since ??= DateTime.now();

  Future<void> pause() async {
    final s = _since;
    _since = null;
    if (s == null) return;
    var span = DateTime.now().difference(s);
    if (span > maxSpan) span = maxSpan;
    if (span.inSeconds <= 0) return;
    await AppDb.instance.bumpStat('seconds', by: span.inSeconds);
  }

  /// Ghi phần thời gian đã qua mà vẫn tiếp tục đếm (để thống kê luôn mới).
  Future<void> flush() async {
    if (_since == null) return;
    await pause();
    resume();
  }
}

/// Một mục tiêu tuần: [done]/[target].
class WeeklyGoal {
  final String id, emoji, title;
  final int done, target;
  const WeeklyGoal(this.id, this.emoji, this.title, this.done, this.target);
  bool get met => done >= target;
  double get ratio => target == 0 ? 1 : (done / target).clamp(0, 1).toDouble();
}

/// Huy hiệu và điều kiện mở.
class AppBadge {
  final String id, emoji, name, how;
  final bool Function(ProgressSnapshot s) test;
  const AppBadge(this.id, this.emoji, this.name, this.how, this.test);
}

/// Số liệu tổng để xét huy hiệu.
class ProgressSnapshot {
  final int learned, known, streak, minutesTotal, speaking, shadowing;
  final int toeicSets, toeicPerfect, mistakesFixed, weeksDone, gamesBest;
  const ProgressSnapshot({
    this.learned = 0,
    this.known = 0,
    this.streak = 0,
    this.minutesTotal = 0,
    this.speaking = 0,
    this.shadowing = 0,
    this.toeicSets = 0,
    this.toeicPerfect = 0,
    this.mistakesFixed = 0,
    this.weeksDone = 0,
    this.gamesBest = 0,
  });
}

class Progress {
  static DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

  /// Mục tiêu tuần này (tuần tính từ thứ Hai).
  static Future<List<WeeklyGoal>> weeklyGoals({DateTime? now}) async {
    now ??= DateTime.now();
    final days = await AppDb.instance.recentStats(now.weekday, until: now);
    return goalsFrom(days);
  }

  @visibleForTesting
  static List<WeeklyGoal> goalsFrom(List<DayStat> days) {
    final studied = days.where((d) => d.studied).length;
    final words = days.fold(0, (a, d) => a + d.newWords);
    final talk = days.fold(0, (a, d) => a + d.speaking + d.shadowing);
    return [
      WeeklyGoal('days', '📅', 'Học đủ 5 ngày', studied, 5),
      WeeklyGoal('words', '📚', 'Học 50 từ mới', words, 50),
      WeeklyGoal('talk', '🗣️', 'Luyện nói 3 buổi', talk, 3),
    ];
  }

  static const badges = [
    AppBadge('first-word', '🌱', 'Hạt giống', 'Học từ đầu tiên', _w1),
    AppBadge('words-50', '📗', '50 từ', 'Học 50 từ', _w50),
    AppBadge('words-100', '📘', '100 từ', 'Học 100 từ', _w100),
    AppBadge('known-30', '🧠', 'Trí nhớ tốt', 'Thuộc hẳn 30 từ (ôn tới mức 14 ngày)', _k30),
    AppBadge('streak-3', '🔥', 'Khởi động', 'Học 3 ngày liên tiếp', _s3),
    AppBadge('streak-7', '⚡', 'Một tuần bền bỉ', 'Học 7 ngày liên tiếp', _s7),
    AppBadge('streak-30', '👑', 'Một tháng không nghỉ', 'Học 30 ngày liên tiếp', _s30),
    AppBadge('talk-1', '🎤', 'Dám nói', 'Nói chuyện với AI lần đầu', _t1),
    AppBadge('talk-10', '🗣️', 'Hay chuyện', 'Nói với AI hoặc đóng vai 10 buổi', _t10),
    AppBadge('shadow-20', '🦜', 'Con vẹt chăm chỉ', 'Shadowing 20 câu', _sh20),
    AppBadge('toeic-5', '📝', 'Sĩ tử', 'Làm 5 đề TOEIC mini', _to5),
    AppBadge('toeic-perfect', '💯', 'Điểm tuyệt đối', 'Đúng 10/10 một đề TOEIC mini', _toP),
    AppBadge('fix-20', '🩹', 'Sửa sai', 'Sửa xong 20 lỗi trong sổ lỗi sai', _f20),
    AppBadge('week-goal', '🏅', 'Hoàn thành tuần', 'Đạt đủ 3 mục tiêu một tuần', _wk1),
    AppBadge('hours-10', '⏰', '10 giờ học', 'Tổng thời gian học 10 giờ', _h10),
  ];
  static bool _w1(ProgressSnapshot s) => s.learned >= 1;
  static bool _w50(ProgressSnapshot s) => s.learned >= 50;
  static bool _w100(ProgressSnapshot s) => s.learned >= 100;
  static bool _k30(ProgressSnapshot s) => s.known >= 30;
  static bool _s3(ProgressSnapshot s) => s.streak >= 3;
  static bool _s7(ProgressSnapshot s) => s.streak >= 7;
  static bool _s30(ProgressSnapshot s) => s.streak >= 30;
  static bool _t1(ProgressSnapshot s) => s.speaking >= 1;
  static bool _t10(ProgressSnapshot s) => s.speaking >= 10;
  static bool _sh20(ProgressSnapshot s) => s.shadowing >= 20;
  static bool _to5(ProgressSnapshot s) => s.toeicSets >= 5;
  static bool _toP(ProgressSnapshot s) => s.toeicPerfect >= 1;
  static bool _f20(ProgressSnapshot s) => s.mistakesFixed >= 20;
  static bool _wk1(ProgressSnapshot s) => s.weeksDone >= 1;
  static bool _h10(ProgressSnapshot s) => s.minutesTotal >= 600;

  static Future<ProgressSnapshot> snapshot() async {
    final db = AppDb.instance;
    final toeic = await db.attempts('toeic', limit: 1000);
    return ProgressSnapshot(
      learned: await db.countLearned(),
      known: await db.countKnown(),
      streak: await db.streak(),
      minutesTotal: (await db.totalStat('seconds')) ~/ 60,
      speaking: await db.totalStat('speaking'),
      shadowing: await db.totalStat('shadowing'),
      toeicSets: toeic.length,
      toeicPerfect: toeic.where((a) => a.$1 == a.$2).length,
      mistakesFixed: await db.countMistakes(resolved: true),
      weeksDone: Settings.instance.weeksDone.length,
    );
  }

  /// Xét lại mục tiêu tuần và huy hiệu. Trả về các huy hiệu mới mở.
  static Future<List<AppBadge>> check() async {
    final goals = await weeklyGoals();
    if (goals.every((g) => g.met)) {
      await Settings.instance.addWeekDone(AppDb.dayKey(mondayOf(DateTime.now())));
    }
    final snap = await snapshot();
    final have = Settings.instance.badges;
    final fresh = [
      for (final b in badges)
        if (!have.containsKey(b.id) && b.test(snap)) b
    ];
    for (final b in fresh) {
      await Settings.instance.unlockBadge(b.id, DateTime.now());
    }
    return fresh;
  }

  /// Ước tính điểm TOEIC (sơ bộ) từ điểm khởi đầu và tỉ lệ đúng đề TOEIC mini.
  /// [answered] = số câu mini đã làm gần đây, [correct] = số câu đúng.
  /// Chưa đủ 10 câu thì trả về điểm khởi đầu.
  static int estimateToeic({required int start, required int answered, required int correct}) {
    if (answered < 10) return start;
    final acc = correct / answered;
    const pts = [(0.0, 10.0), (0.25, 200.0), (0.5, 450.0), (0.7, 650.0), (0.85, 800.0), (1.0, 950.0)];
    var perf = pts.last.$2;
    for (var i = 1; i < pts.length; i++) {
      if (acc <= pts[i].$1) {
        final (x0, y0) = pts[i - 1];
        final (x1, y1) = pts[i];
        perf = y0 + (acc - x0) / (x1 - x0) * (y1 - y0);
        break;
      }
    }
    final w = (answered / 60).clamp(0.0, 0.8);
    final est = (1 - w) * start + w * perf;
    return ((est / 5).round() * 5).clamp(10, 990);
  }

  /// Ước tính từ 10 đề mini gần nhất.
  static Future<(int, int, int)> toeicEstimate() async {
    final recent = await AppDb.instance.attempts('toeic', limit: 10);
    final answered = recent.fold(0, (a, r) => a + r.$2);
    final correct = recent.fold(0, (a, r) => a + r.$1);
    final start = Settings.instance.toeicStart;
    return (estimateToeic(start: start, answered: answered, correct: correct), answered, correct);
  }
}
