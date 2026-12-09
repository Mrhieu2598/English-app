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
  static const reviewSteps = [1, 3, 7, 14, 30, 60];

  /// [path] = inMemoryDatabasePath trong test.
  Future<void> open({String? path}) async {
    path ??= p.join(await getDatabasesPath(), 'english_app.db');
    _db = await openDatabase(path, version: 1, onCreate: (db, _) async {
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
  Future<void> recordAnswer(Word w, bool remembered) async {
    final now = DateTime.now();
    if (remembered) {
      final idx = reviewSteps.indexOf(w.intervalDays);
      w.intervalDays = idx < 0
          ? reviewSteps.first
          : reviewSteps[(idx + 1).clamp(0, reviewSteps.length - 1)];
      w.due = now.add(Duration(days: w.intervalDays));
      w.correct++;
      w.status = w.intervalDays >= 14 ? 'known' : 'learning';
    } else {
      w.intervalDays = 0;
      w.due = now.add(const Duration(minutes: 10));
      w.wrong++;
      w.status = 'learning';
    }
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
  Future<int> startAttempt(String type, int total) => _db.insert('test_attempts', {
        'type': type,
        'started_at': DateTime.now().millisecondsSinceEpoch,
        'score': 0,
        'total': total,
      });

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
}
