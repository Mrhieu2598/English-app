import '../models.dart';

/// Chọn từ theo ngày: cùng một ngày luôn ra cùng một từ.
class Daily {
  static String dayKey(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  static int _dayNumber(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// Từ cho game "Từ bí ẩn": chỉ chữ cái, dài 4-[maxLen] ký tự.
  static Word puzzleWord(List<Word> all, DateTime day, {int maxLen = 8}) {
    final pool = all
        .where((w) => RegExp(r'^[a-z]+$').hasMatch(w.word) && w.word.length >= 4 && w.word.length <= maxLen)
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return pool[(_dayNumber(day) * 37) % pool.length];
  }

  /// "Từ của ngày" cho widget màn hình chính (khác với đáp án game).
  static Word wordOfDay(List<Word> all, DateTime day) {
    final pool = List.of(all)..sort((a, b) => a.id.compareTo(b.id));
    return pool[(_dayNumber(day) * 13 + 5) % pool.length];
  }
}
