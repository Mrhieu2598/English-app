import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models.dart';

/// Toàn bộ dữ liệu lưu trong SQLite trên máy.
class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();
  late Database _db;

  /// Khoảng cách ôn tập (ngày) theo số lần nhớ liên tiếp.
  static const reviewSteps = [1, 3, 7, 14, 30, 60, 120, 240];

  /// Mức tự đánh giá khi ôn: Quên / Khó / Nhớ / Dễ.
  static const again = 0, hard = 1, good = 2, easy = 3;

  /// Số ngày tới lần ôn sau nếu chọn [grade] khi đang ở khoảng [current]
  /// ngày. 0 = ôn lại sau 10 phút.
  static int nextInterval(int current, int grade) {
    final idx = reviewSteps.indexOf(current);
    int step(int i) => reviewSteps[i.clamp(0, reviewSteps.length - 1)];
    switch (grade) {
      case again:
        return 0;
      case hard:
        return idx < 0 ? step(0) : step(idx);
      case easy:
        return idx < 0 ? step(1) : step(idx + 2);
      default:
        return idx < 0 ? step(0) : step(idx + 1);
    }
  }

  /// [path] = inMemoryDatabasePath trong test.
  Future<void> open({String? path}) async {
    path ??= p.join(await getDatabasesPath(), 'english_app.db');
    _db = await openDatabase(path, version: 2,
        onUpgrade: (db, from, _) async {
      if (from < 2) await _createV2(db);
    }, onCreate: (db, _) async {
      await _createV2(db);
      await db.execute('''CREATE TABLE words(
        id INTEGER PRIMARY KEY AUTOINCREMENT, word TEXT, pos TEXT,
        meaning_vi TEXT, example_en TEXT, example_vi TEXT, emoji TEXT,
        topic TEXT, ipa TEXT, audio_url TEXT, image_url TEXT)''');
      await db.execute('''CREATE TABLE user_words(
        word_id INTEGER PRIMARY KEY, status TEXT, interval_days INTEGER,
        due INTEGER, correct INTEGER, wrong INTEGER, last_reviewed INTEGER)''');
      await db.execute('''CREATE TABLE study_sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT, confirmed_at INTEGER)''');
      await db.execute('''CREATE TABLE chat_messages(
        id INTEGER PRIMARY KEY AUTOINCREMENT, scenario TEXT, role TEXT,
        text TEXT, correction TEXT, created_at INTEGER)''');
      await db.execute('''CREATE TABLE test_attempts(
        id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT, started_at INTEGER,
        score INTEGER, total INTEGER)''');
      await db.execute('''CREATE TABLE test_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, attempt_id INTEGER, word_id INTEGER,
        question_type TEXT, prompt TEXT, user_answer TEXT, is_correct INTEGER,
        ai_feedback TEXT)''');
      // Nạp kho từ từ assets/words.json
      final list = jsonDecode(await rootBundle.loadString('assets/words.json'))
          as List<dynamic>;
      final batch = db.batch();
      for (final w in list) {
        batch.insert('words', {
          'word': w['word'],
          'pos': w['pos'],
          'meaning_vi': w['meaningVi'],
          'example_en': w['exampleEn'],
          'example_vi': w['exampleVi'],
          'emoji': w['emoji'],
          'topic': w['topic'],
        });
      }
      await batch.commit(noResult: true);
    });
  }

  /// Bảng thêm ở bản 2: sổ lỗi sai và thống kê theo ngày.
  static Future<void> _createV2(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS mistakes(
      id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT, word_id INTEGER,
      wrong TEXT, fix TEXT, note TEXT, source TEXT, created_at INTEGER,
      times INTEGER DEFAULT 1, right_streak INTEGER DEFAULT 0,
      resolved INTEGER DEFAULT 0)''');
    await db.execute('''CREATE TABLE IF NOT EXISTS daily_stats(
      day TEXT PRIMARY KEY, seconds INTEGER DEFAULT 0, new_words INTEGER DEFAULT 0,
      reviews INTEGER DEFAULT 0, tests INTEGER DEFAULT 0, speaking INTEGER DEFAULT 0,
      shadowing INTEGER DEFAULT 0, toeic INTEGER DEFAULT 0)''');
  }

  Future<void> close() => _db.close();

  static const _select = '''SELECT w.*, u.status, u.interval_days, u.due,
      u.correct, u.wrong FROM words w LEFT JOIN user_words u ON u.word_id = w.id''';

  Future<List<String>> topics() async {
    final rows = await _db.rawQuery('SELECT DISTINCT topic FROM words ORDER BY id');
    return rows.map((r) => r['topic'] as String).toList();
  }

  Future<List<Word>> wordsInTopic(String topic) async {
    final rows = await _db.rawQuery('$_select WHERE w.topic = ? ORDER BY w.id', [topic]);
    return rows.map(Word.fromRow).toList();
  }

  /// Từ chưa học, theo thứ tự kho từ.
  Future<List<Word>> newWords(int limit) async {
    final rows = await _db.rawQuery(
        '$_select WHERE u.word_id IS NULL ORDER BY w.id LIMIT ?', [limit]);
    return rows.map(Word.fromRow).toList();
  }

  /// Từ đã học và đến hạn ôn.
  Future<List<Word>> dueWords() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = await _db.rawQuery(
        '$_select WHERE u.word_id IS NOT NULL AND u.due <= ? ORDER BY u.due', [now]);
    return rows.map(Word.fromRow).toList();
  }

  Future<int> _count(String sql, [List<Object?> args = const []]) async =>
      Sqflite.firstIntValue(await _db.rawQuery(sql, args)) ?? 0;

  Future<int> countDue() => _count(
      'SELECT COUNT(*) FROM user_words WHERE due <= ?',
      [DateTime.now().millisecondsSinceEpoch]);
  Future<int> countLearned() => _count('SELECT COUNT(*) FROM user_words');
  Future<int> countKnown() =>
      _count("SELECT COUNT(*) FROM user_words WHERE status = 'known'");

  /// Số từ đến hạn ôn trong ngày mai.
  Future<int> countDueTomorrow() {
    final now = DateTime.now();
    final endToday = DateTime(now.year, now.month, now.day + 1);
    final endTomorrow = DateTime(now.year, now.month, now.day + 2);
    return _count('SELECT COUNT(*) FROM user_words WHERE due >= ? AND due < ?',
        [endToday.millisecondsSinceEpoch, endTomorrow.millisecondsSinceEpoch]);
  }
  Future<int> countNew() => _count(
      'SELECT COUNT(*) FROM words w LEFT JOIN user_words u ON u.word_id = w.id WHERE u.word_id IS NULL');

  Future<List<Word>> allWords() async {
    final rows = await _db.rawQuery('$_select ORDER BY w.id');
    return rows.map(Word.fromRow).toList();
  }

  Future<List<Word>> learnedWords() async {
    final rows = await _db.rawQuery('$_select WHERE u.word_id IS NOT NULL');
    return rows.map(Word.fromRow).toList();
  }

  /// Tiến độ mỗi chủ đề: (số từ đã học, tổng số từ).
  Future<Map<String, (int, int)>> topicProgress() async {
    final rows = await _db.rawQuery('''SELECT w.topic, COUNT(*) total,
        SUM(CASE WHEN u.word_id IS NOT NULL THEN 1 ELSE 0 END) learned
        FROM words w LEFT JOIN user_words u ON u.word_id = w.id GROUP BY w.topic''');
    return {
      for (final r in rows)
        r['topic'] as String: ((r['learned'] as int?) ?? 0, r['total'] as int)
    };
  }

  Future<void> saveWordMedia(Word w) => _db.update(
      'words', {'ipa': w.ipa, 'audio_url': w.audioUrl, 'image_url': w.imageUrl},
      where: 'id = ?', whereArgs: [w.id]);

  /// Ghi kết quả học/ôn một từ (ôn tập ngắt quãng).
  Future<void> recordAnswer(Word w, bool remembered) =>
      recordGrade(w, remembered ? good : again);

  /// Ghi kết quả ôn theo 4 mức [again]/[hard]/[good]/[easy].
  Future<void> recordGrade(Word w, int grade) async {
    final now = DateTime.now();
    final wasNew = !w.isLearned;
    w.intervalDays = nextInterval(w.intervalDays, grade);
    if (grade == again) {
      w.due = now.add(const Duration(minutes: 10));
      w.wrong++;
      w.status = 'learning';
    } else {
      w.due = now.add(Duration(days: w.intervalDays));
      w.correct++;
      w.status = w.intervalDays >= 14 ? 'known' : 'learning';
    }
    await bumpStat(wasNew ? 'new_words' : 'reviews');
    await _db.insert(
        'user_words',
        {
          'word_id': w.id,
          'status': w.status,
          'interval_days': w.intervalDays,
          'due': w.due!.millisecondsSinceEpoch,
          'correct': w.correct,
          'wrong': w.wrong,
          'last_reviewed': now.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---- Buổi học / chuỗi ngày ----
  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> confirmStudy() => _db.insert('study_sessions', {
        'date': dayKey(DateTime.now()),
        'confirmed_at': DateTime.now().millisecondsSinceEpoch,
      });

  Future<bool> confirmedOn(DateTime day) async {
    final r = await _db.query('study_sessions',
        where: 'date = ?', whereArgs: [dayKey(day)], limit: 1);
    return r.isNotEmpty;
  }

  /// Số ngày học liên tiếp tính tới hôm nay (hoặc hôm qua nếu hôm nay chưa học).
  Future<int> streak() async {
    final rows = await _db.rawQuery('SELECT DISTINCT date FROM study_sessions');
    final days = rows.map((r) => r['date'] as String).toSet();
    var d = DateTime.now();
    if (!days.contains(dayKey(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(dayKey(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  // ---- Chat ----
  Future<void> saveChat(String scenario, ChatMessage m) => _db.insert('chat_messages', {
        'scenario': scenario,
        'role': m.role,
        'text': m.text,
        'correction': m.correction,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

  // ---- Test ----
  Future<int> startAttempt(String type, int total) async {
    await bumpStat(type == 'toeic' ? 'toeic' : 'tests');
    return _db.insert('test_attempts', {
      'type': type,
      'started_at': DateTime.now().millisecondsSinceEpoch,
      'score': 0,
      'total': total,
    });
  }

  Future<void> saveTestItem(int attemptId, int wordId, String type, String prompt,
          String answer, bool ok, [String? feedback]) =>
      _db.insert('test_items', {
        'attempt_id': attemptId,
        'word_id': wordId,
        'question_type': type,
        'prompt': prompt,
        'user_answer': answer,
        'is_correct': ok ? 1 : 0,
        'ai_feedback': feedback,
      });

  Future<void> finishAttempt(int id, int score) =>
      _db.update('test_attempts', {'score': score}, where: 'id = ?', whereArgs: [id]);
  Future<int> countAttempts(String type) =>
      _count('SELECT COUNT(*) FROM test_attempts WHERE type = ?', [type]);

  /// Kết quả các lần làm bài loại [type], mới nhất trước: (điểm, tổng).
  Future<List<(int, int)>> attempts(String type, {int limit = 20}) async {
    final rows = await _db.query('test_attempts',
        where: 'type = ? AND total > 0', whereArgs: [type], orderBy: 'id DESC', limit: limit);
    return [for (final r in rows) ((r['score'] as int?) ?? 0, r['total'] as int)];
  }

  /// Tỉ lệ đúng theo từng Part TOEIC (question_type = 'toeic-p1'...'toeic-p7').
  Future<Map<int, (int, int)>> toeicPartStats() async {
    final rows = await _db.rawQuery('''SELECT question_type t, SUM(is_correct) ok, COUNT(*) n
        FROM test_items WHERE question_type LIKE 'toeic-p%' GROUP BY question_type''');
    return {
      for (final r in rows)
        int.parse((r['t'] as String).substring(7)): (((r['ok'] as int?) ?? 0), r['n'] as int)
    };
  }

  // ---- Thống kê theo ngày ----
  static const statColumns = [
    'seconds', 'new_words', 'reviews', 'tests', 'speaking', 'shadowing', 'toeic'
  ];

  /// Cộng [by] vào cột [column] của ngày hôm nay (hoặc [day]).
  Future<void> bumpStat(String column, {int by = 1, DateTime? day}) async {
    assert(statColumns.contains(column));
    final k = dayKey(day ?? DateTime.now());
    await _db.insert('daily_stats', {'day': k}, conflictAlgorithm: ConflictAlgorithm.ignore);
    await _db.rawUpdate('UPDATE daily_stats SET $column = $column + ? WHERE day = ?', [by, k]);
  }

  /// Thống kê [days] ngày gần nhất, cũ trước mới sau (ngày trống = 0).
  Future<List<DayStat>> recentStats(int days, {DateTime? until}) async {
    final now = until ?? DateTime.now();
    final list = [
      for (var i = days - 1; i >= 0; i--) DateTime(now.year, now.month, now.day - i)
    ];
    final rows = await _db.query('daily_stats',
        where: 'day >= ? AND day <= ?', whereArgs: [dayKey(list.first), dayKey(list.last)]);
    final byDay = {for (final r in rows) r['day'] as String: r};
    final confirmed = (await _db.rawQuery(
            'SELECT DISTINCT date FROM study_sessions WHERE date >= ?', [dayKey(list.first)]))
        .map((r) => r['date'] as String)
        .toSet();
    return [
      for (final d in list)
        DayStat.fromRow(d, byDay[dayKey(d)] ?? const {}, confirmed.contains(dayKey(d)))
    ];
  }

  /// Tổng một cột thống kê trên mọi ngày.
  Future<int> totalStat(String column) {
    assert(statColumns.contains(column));
    return _count('SELECT COALESCE(SUM($column), 0) FROM daily_stats');
  }

  // ---- Sổ lỗi sai ----
  /// Ghi một từ làm sai. Nếu từ đã có trong sổ thì tăng số lần sai.
  Future<void> addWordMistake(Word w, String source, {String? note}) async {
    final r = await _db.query('mistakes',
        where: "kind = 'word' AND word_id = ?", whereArgs: [w.id], limit: 1);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (r.isNotEmpty) {
      await _db.rawUpdate(
          'UPDATE mistakes SET times = times + 1, right_streak = 0, resolved = 0, source = ?, created_at = ? WHERE id = ?',
          [source, now, r.first['id']]);
      return;
    }
    await _db.insert('mistakes', {
      'kind': 'word',
      'word_id': w.id,
      'wrong': w.word,
      'fix': w.meaningVi,
      'note': note,
      'source': source,
      'created_at': now,
    });
  }

  /// Ghi một câu nói/viết sai (hoặc câu hỏi làm sai) và cách sửa.
  Future<void> addSentenceMistake(String wrong, String fix, String source, {String? note}) async {
    wrong = wrong.trim();
    fix = fix.trim();
    if (wrong.isEmpty || fix.isEmpty) return;
    final r = await _db.query('mistakes',
        where: "kind = 'sentence' AND wrong = ?", whereArgs: [wrong], limit: 1);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (r.isNotEmpty) {
      await _db.rawUpdate(
          'UPDATE mistakes SET times = times + 1, right_streak = 0, resolved = 0, fix = ?, note = ?, created_at = ? WHERE id = ?',
          [fix, note, now, r.first['id']]);
      return;
    }
    await _db.insert('mistakes', {
      'kind': 'sentence',
      'wrong': wrong,
      'fix': fix,
      'note': note,
      'source': source,
      'created_at': now,
    });
  }

  /// Lỗi trong sổ, mới nhất trước. [kind]: 'word' | 'sentence' | null (cả hai).
  Future<List<Mistake>> mistakes({String? kind, bool resolved = false}) async {
    final rows = await _db.rawQuery('''SELECT m.*, w.word w_word, w.meaning_vi w_meaning,
        w.example_en w_example, w.emoji w_emoji FROM mistakes m
        LEFT JOIN words w ON m.kind = 'word' AND w.id = m.word_id
        WHERE m.resolved = ? ${kind == null ? '' : 'AND m.kind = ?'}
        ORDER BY m.created_at DESC, m.id DESC''', [resolved ? 1 : 0, ?kind]);
    return rows.map(Mistake.fromRow).toList();
  }

  Future<int> countMistakes({bool resolved = false}) =>
      _count('SELECT COUNT(*) FROM mistakes WHERE resolved = ?', [resolved ? 1 : 0]);

  /// Ôn lại một lỗi: đúng [Mistake.toResolve] lần liền thì coi như đã sửa xong.
  Future<bool> practiceMistake(Mistake m, bool ok) async {
    m.rightStreak = ok ? m.rightStreak + 1 : 0;
    final done = m.rightStreak >= Mistake.toResolve;
    await _db.update('mistakes', {'right_streak': m.rightStreak, 'resolved': done ? 1 : 0},
        where: 'id = ?', whereArgs: [m.id]);
    return done;
  }

  Future<void> deleteMistake(int id) => _db.delete('mistakes', where: 'id = ?', whereArgs: [id]);

  Future<Word?> wordById(int id) async {
    final rows = await _db.rawQuery('$_select WHERE w.id = ?', [id]);
    return rows.isEmpty ? null : Word.fromRow(rows.first);
  }
}

/// Số liệu một ngày.
class DayStat {
  final DateTime day;
  final int seconds, newWords, reviews, tests, speaking, shadowing, toeic;
  final bool confirmed;
  const DayStat(this.day,
      {this.seconds = 0,
      this.newWords = 0,
      this.reviews = 0,
      this.tests = 0,
      this.speaking = 0,
      this.shadowing = 0,
      this.toeic = 0,
      this.confirmed = false});

  factory DayStat.fromRow(DateTime d, Map<String, Object?> r, bool confirmed) => DayStat(d,
      seconds: (r['seconds'] as int?) ?? 0,
      newWords: (r['new_words'] as int?) ?? 0,
      reviews: (r['reviews'] as int?) ?? 0,
      tests: (r['tests'] as int?) ?? 0,
      speaking: (r['speaking'] as int?) ?? 0,
      shadowing: (r['shadowing'] as int?) ?? 0,
      toeic: (r['toeic'] as int?) ?? 0,
      confirmed: confirmed);

  int get minutes => (seconds / 60).round();

  /// Ngày có học: đã xác nhận, có học từ / làm bài / nói, hoặc mở app từ 5 phút.
  bool get studied =>
      confirmed ||
      newWords + reviews + tests + speaking + shadowing + toeic > 0 ||
      seconds >= 300;
}
