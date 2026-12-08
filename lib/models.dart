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
