/// Một từ vựng trong kho từ.
class Word {
  final int id;
  final String word;
  final String pos;
  final String meaningVi;
  final String exampleEn;
  final String exampleVi;
  final String emoji;
  final String topic;
  String? ipa;
  String? audioUrl;
  String? imageUrl;

  // Trạng thái học (bảng user_words). status: new | learning | known
  String status;
  int intervalDays;
  DateTime? due;
  int correct;
  int wrong;

  Word({
    required this.id,
    required this.word,
    required this.pos,
    required this.meaningVi,
    required this.exampleEn,
    required this.exampleVi,
    required this.emoji,
    required this.topic,
    this.ipa,
    this.audioUrl,
    this.imageUrl,
    this.status = 'new',
    this.intervalDays = 0,
    this.due,
    this.correct = 0,
    this.wrong = 0,
  });

  factory Word.fromRow(Map<String, Object?> r) => Word(
        id: r['id'] as int,
        word: r['word'] as String,
        pos: r['pos'] as String,
        meaningVi: r['meaning_vi'] as String,
        exampleEn: r['example_en'] as String,
        exampleVi: r['example_vi'] as String,
        emoji: r['emoji'] as String,
        topic: r['topic'] as String,
        ipa: r['ipa'] as String?,
        audioUrl: r['audio_url'] as String?,
        imageUrl: r['image_url'] as String?,
        status: (r['status'] as String?) ?? 'new',
        intervalDays: (r['interval_days'] as int?) ?? 0,
        due: r['due'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r['due'] as int),
        correct: (r['correct'] as int?) ?? 0,
        wrong: (r['wrong'] as int?) ?? 0,
      );

  bool get isLearned => status != 'new';
}

class ChatMessage {
  final String role; // 'user' | 'ai'
  final String text;
  final String? correction;
  ChatMessage(this.role, this.text, [this.correction]);
}

/// Một lỗi trong sổ lỗi sai.
/// kind 'word': [wrong] là từ tiếng Anh, [fix] là nghĩa.
/// kind 'sentence': [wrong] là câu sai (hoặc câu hỏi), [fix] là câu đúng (đáp án).
class Mistake {
  static const toResolve = 2; // đúng 2 lần liền thì xong
  final int id;
  final String kind;
  final int? wordId;
  final String wrong, fix;
  final String? note, source, emoji, example;
  final int times;
  int rightStreak;
  final DateTime createdAt;

  Mistake({
    required this.id,
    required this.kind,
    this.wordId,
    required this.wrong,
    required this.fix,
    this.note,
    this.source,
    this.emoji,
    this.example,
    this.times = 1,
    this.rightStreak = 0,
    required this.createdAt,
  });

  bool get isWord => kind == 'word';

  factory Mistake.fromRow(Map<String, Object?> r) => Mistake(
        id: r['id'] as int,
        kind: r['kind'] as String,
        wordId: r['word_id'] as int?,
        wrong: (r['w_word'] as String?) ?? (r['wrong'] as String? ?? ''),
        fix: (r['w_meaning'] as String?) ?? (r['fix'] as String? ?? ''),
        note: r['note'] as String?,
        source: r['source'] as String?,
        emoji: r['w_emoji'] as String?,
        example: r['w_example'] as String?,
        times: (r['times'] as int?) ?? 1,
        rightStreak: (r['right_streak'] as int?) ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch((r['created_at'] as int?) ?? 0),
      );

  static const sourceNames = {
    'test': 'Bài test',
    'game': 'Trò chơi',
    'chat': 'Nói với AI',
    'roleplay': 'Đóng vai',
    'shadowing': 'Shadowing',
    'toeic': 'TOEIC mini',
  };
  String get sourceName => sourceNames[source] ?? (source ?? '');
}
