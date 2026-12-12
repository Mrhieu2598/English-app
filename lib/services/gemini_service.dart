import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import 'level.dart';
import 'settings.dart';

class GeminiException implements Exception {
  final String message;
  GeminiException(this.message);
  @override
  String toString() => message;
}

/// Gọi Gemini API (Google AI Studio). Key nhập trong màn hình Cài đặt.
class GeminiService {
  @visibleForTesting
  GeminiService();
  static GeminiService instance = GeminiService();

  /// Model mặc định. Google hay ngừng model cũ, nên nếu bị 404 app tự thử
  /// các model dự phòng và nhớ model chạy được.
  static const defaultModel = 'gemini-3.5-flash-lite';
  static const fallbackModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.5-flash',
    'gemini-3.1-flash-lite',
    'gemini-3-flash-preview',
  ];

  Future<Map<String, dynamic>> _generateJson({
    required String system,
    required List<Map<String, dynamic>> contents,
    required Map<String, dynamic> schema,
    double temperature = 0.7,
  }) async {
    final key = await Settings.instance.geminiKey();
    if (key == null || key.isEmpty) {
      throw GeminiException('Chưa có Gemini API key. Vào Cài đặt để nhập key.');
    }
    final body = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': system},
        ],
      },
      'contents': contents,
      'generationConfig': {
        'temperature': temperature,
        'responseMimeType': 'application/json',
        'responseSchema': schema,
      },
    });

    // Thứ tự thử: model trong Cài đặt, rồi các model dự phòng.
    final tried = <String>{};
    final queue = <String>[Settings.instance.geminiModel, ...fallbackModels];
    String? lastError;
    while (queue.isNotEmpty) {
      final model = queue.removeAt(0).trim();
      if (model.isEmpty || !tried.add(model)) continue;
      final r = await http
          .post(
            Uri.parse(
              'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
            ),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: body,
          )
          .timeout(const Duration(seconds: 40));
      final text = utf8.decode(r.bodyBytes);
      if (r.statusCode == 404) {
        // Google thường gợi ý model thay thế: "...use models/xxx ..."
        final hint = RegExp(r'models/([a-z0-9.\-]+)')
            .allMatches(text)
            .map((m) => m.group(1)!)
            .where((m) => m != model);
        queue.insertAll(0, hint);
        lastError = 'Model $model không còn dùng được.';
        continue;
      }
      if (r.statusCode != 200) {
        throw GeminiException(_friendlyError(r.statusCode, text));
      }
      if (model != Settings.instance.geminiModel) {
        await Settings.instance.setGeminiModel(model); // nhớ model chạy được
      }
      final data = jsonDecode(text) as Map<String, dynamic>;
      final out =
          data['candidates']?[0]?['content']?['parts']?[0]?['text'] as String?;
      if (out == null) {
        throw GeminiException('Gemini không trả lời. Thử lại nhé.');
      }
      return jsonDecode(out) as Map<String, dynamic>;
    }
    throw GeminiException(
      '$lastError Không tìm được model Gemini nào dùng được. Vào Cài đặt nhập tên model mới (xem ở aistudio.google.com).',
    );
  }

  static String _friendlyError(int code, String body) {
    String msg = body;
    try {
      msg = (jsonDecode(body)['error']['message'] as String?) ?? body;
    } catch (_) {}
    if (code == 400 && msg.contains('API key')) {
      return 'Gemini API key không đúng. Vào Cài đặt kiểm tra lại key.';
    }
    if (code == 403) {
      return 'Key không có quyền dùng Gemini (403). Kiểm tra key trong AI Studio.';
    }
    if (code == 429) {
      return 'Hết lượt miễn phí tạm thời (429). Đợi một lúc rồi thử lại.';
    }
    if (code >= 500) {
      return 'Máy chủ Gemini đang bận ($code). Thử lại sau ít phút.';
    }
    return 'Gemini báo lỗi $code: $msg';
  }

  /// Một lượt hội thoại. Trả về câu trả lời và ghi chú sửa lỗi (nếu có).
  Future<ChatMessage> chat({
    required String scenario,
    required List<ChatMessage> history,
    required List<String> learnedWords,
  }) async {
    final system =
        '''
You are a friendly English conversation partner for ${Level.current.aiDescription}.
Role-play this situation: $scenario.
Rules:
- Reply in 1-2 short sentences, simple words, then ask one question to keep the talk going.
- When natural, reuse some of these words the learner studied: ${learnedWords.take(40).join(', ')}.
- In "correction", check the learner's LAST message. If it has grammar or word mistakes,
  write the corrected sentence and a very short explanation in Vietnamese.
  If it is fine, return an empty string.''';
    final contents = [
      for (final m in history)
        {
          'role': m.role == 'user' ? 'user' : 'model',
          'parts': [
            {'text': m.text},
          ],
        },
    ];
    final j = await _generateJson(
      system: system,
      contents: contents,
      schema: {
        'type': 'OBJECT',
        'properties': {
          'reply': {'type': 'STRING'},
          'correction': {'type': 'STRING'},
        },
        'required': ['reply', 'correction'],
      },
    );
    final corr = (j['correction'] as String? ?? '').trim();
    return ChatMessage('ai', j['reply'] as String, corr.isEmpty ? null : corr);
  }

  /// Nghe bản ghi âm người học đọc [word] và chấm phát âm.
  /// Trả về {heard, correct, score (0-10), tip (tiếng Việt)}.
  Future<Map<String, dynamic>> checkPronunciation({
    required String word,
    required Uint8List wav,
  }) {
    return _generateJson(
      system:
          '''
You are an English pronunciation coach for a Vietnamese beginner.
The learner tried to say the English word "$word". Listen to the audio.
- "heard": the word(s) you actually heard, in English letters.
- "correct": true if a native listener would understand it as "$word".
- "score": 0-10 for pronunciation quality (stress, final consonants, vowels).
- "tip": one short, concrete tip in Vietnamese (max 25 words), e.g. which sound to fix.
If the audio is silent or unclear, heard = "", correct = false, score = 0.''',
      temperature: 0.1,
      contents: [
        {
          'role': 'user',
          'parts': [
            {
              'inlineData': {
                'mimeType': 'audio/wav',
                'data': base64Encode(wav),
              },
            },
            {'text': 'Target word: $word'},
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'heard': {'type': 'STRING'},
          'correct': {'type': 'BOOLEAN'},
          'score': {'type': 'INTEGER'},
          'tip': {'type': 'STRING'},
        },
        'required': ['heard', 'correct', 'score', 'tip'],
      },
    );
  }

  /// Nhận xét cả buổi nói chuyện live: các câu sai và cách nói đúng.
  Future<Map<String, dynamic>> reviewConversation(
    List<ChatMessage> transcript, {
    String? mission,
  }) {
    final text = transcript
        .map((m) => '${m.role == 'user' ? 'Learner' : 'AI'}: ${m.text}')
        .join('\n');
    return _generateJson(
      system:
          '''
You review a spoken English role-play conversation of ${Level.current.aiDescription}.
The transcript was produced by speech recognition, so ignore punctuation and
capitalisation. List up to 6 of the learner's most useful mistakes.
For each item: "said" (what the learner said), "better" (natural correct English),
"why" (short explanation in Vietnamese). Then "summary": 1-2 encouraging sentences in Vietnamese.
"scores": 0-10 each for "fluency", "grammar", "vocabulary" and "task" (did the learner reach the goal
of the role-play${mission == null ? '' : ': $mission'}).
"phrases": 3 useful natural English phrases for this situation, each with "en" and "vi".''',
      temperature: 0.2,
      contents: [
        {
          'role': 'user',
          'parts': [
            {'text': text},
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'items': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'said': {'type': 'STRING'},
                'better': {'type': 'STRING'},
                'why': {'type': 'STRING'},
              },
              'required': ['said', 'better', 'why'],
            },
          },
          'summary': {'type': 'STRING'},
          'scores': {
            'type': 'OBJECT',
            'properties': {
              'fluency': {'type': 'INTEGER'},
              'grammar': {'type': 'INTEGER'},
              'vocabulary': {'type': 'INTEGER'},
              'task': {'type': 'INTEGER'},
            },
            'required': ['fluency', 'grammar', 'vocabulary', 'task'],
          },
          'phrases': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'en': {'type': 'STRING'},
                'vi': {'type': 'STRING'},
              },
              'required': ['en', 'vi'],
            },
          },
        },
        'required': ['items', 'summary', 'scores', 'phrases'],
      },
    );
  }

  /// Chấm bài viết tự do. Trả về điểm 0-10, nhận xét, lỗi và bài sửa.
  Future<Map<String, dynamic>> gradeWriting({
    required String task,
    required List<String> requiredWords,
    required String answer,
  }) {
    final system =
        '''
You grade short English writing by ${Level.current.aiDescription}.
Task: $task
Words that must be used: ${requiredWords.join(', ')}.
Score 0-10: 4 points grammar, 3 points correct use of the required words,
3 points meaning and completeness. Be encouraging. Write "comment" and each
item of "errors" in Vietnamese. "corrected" is the learner's text rewritten correctly.''';
    return _generateJson(
      system: system,
      temperature: 0.2,
      contents: [
        {
          'role': 'user',
          'parts': [
            {'text': answer},
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'score': {'type': 'INTEGER'},
          'comment': {'type': 'STRING'},
          'errors': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'corrected': {'type': 'STRING'},
        },
        'required': ['score', 'comment', 'errors', 'corrected'],
      },
    );
  }

  /// Tạo một đoạn văn dài + câu hỏi trắc nghiệm kiểu TOEIC.
  /// [kind] = 'listening' (bài nói để nghe) hoặc 'reading' (bài đọc).
  Future<Passage> makePassage({
    required String kind,
    required Level level,
    required List<String> learnedWords,
  }) async {
    final (minW, maxW) = level.passageWords;
    final listening = kind == 'listening';
    final j = await _generateJson(
      system:
          '''
You write TOEIC-style ${listening ? 'listening (Part 4 talk)' : 'reading (Part 7)'} practice for
${level.aiDescription}.
Write ONE ${listening ? 'spoken monologue (announcement, voicemail, tour guide, radio ad, meeting talk...)' : 'text (email, notice, article, advertisement, memo, text-message chat...)'}
of $minW-$maxW words at CEFR ${level.cefr}, about everyday work or life. Pick a fresh topic each time.
${listening ? 'It will be read aloud by text-to-speech: no headings, no bullet points, natural spoken sentences.' : 'Use realistic formatting with line breaks (greeting, paragraphs, signature...).'}
Try to naturally use some of these words the learner studied: ${learnedWords.take(30).join(', ')}.
Then write exactly ${level.questionCount} multiple-choice questions in English (TOEIC style: main idea,
detail, inference, vocabulary in context), each with 4 options and the index (0-3) of the answer.
Vary the answer index. "explainVi": short Vietnamese explanation quoting the key part.
"vocab": 5-8 useful words/phrases from the text with Vietnamese meaning.
"translationVi": natural Vietnamese translation of the whole text.''',
      temperature: 1.0,
      contents: [
        {
          'role': 'user',
          'parts': [
            {
              'text':
                  'Create a new ${listening ? 'listening' : 'reading'} exercise.',
            },
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'title': {'type': 'STRING'},
          'text': {'type': 'STRING'},
          'translationVi': {'type': 'STRING'},
          'questions': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'q': {'type': 'STRING'},
                'options': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                },
                'answer': {'type': 'INTEGER'},
                'explainVi': {'type': 'STRING'},
              },
              'required': ['q', 'options', 'answer', 'explainVi'],
            },
          },
          'vocab': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'word': {'type': 'STRING'},
                'meaningVi': {'type': 'STRING'},
              },
              'required': ['word', 'meaningVi'],
            },
          },
        },
        'required': ['title', 'text', 'translationVi', 'questions', 'vocab'],
      },
    );
    final p = Passage.fromJson(j);
    if (p.text.trim().isEmpty || p.questions.isEmpty) {
      throw GeminiException('AI tạo bài chưa đạt. Bấm thử lại nhé.');
    }
    return p;
  }

  /// Đề bài viết đoạn văn (email / nêu ý kiến) hợp trình độ.
  Future<EssayTask> makeEssayTask(Level level) async {
    final (minW, maxW) = level.essayWords;
    final j = await _generateJson(
      system:
          '''
Create one TOEIC-style writing task for ${level.aiDescription}.
At A1-A2: describe something familiar, or reply to a short simple email.
At B1 and above: respond to an email with requests, or give an opinion with reasons (TOEIC Question 8 style).
The learner must write $minW-$maxW words. Give the task in English ("task"), a Vietnamese
translation ("taskVi"), and 3-4 short Vietnamese hints about ideas or structure ("hintsVi").
If the task is to reply to an email, put that email in "email", otherwise an empty string.''',
      temperature: 1.0,
      contents: [
        {
          'role': 'user',
          'parts': [
            {'text': 'New writing task please.'},
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'task': {'type': 'STRING'},
          'taskVi': {'type': 'STRING'},
          'email': {'type': 'STRING'},
          'hintsVi': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
        },
        'required': ['task', 'taskVi', 'email', 'hintsVi'],
      },
    );
    return EssayTask(
      task: j['task'] as String? ?? '',
      taskVi: j['taskVi'] as String? ?? '',
      email: j['email'] as String? ?? '',
      hintsVi: (j['hintsVi'] as List? ?? []).cast<String>(),
      minWords: minW,
      maxWords: maxW,
    );
  }

  /// Chấm bài viết đoạn văn: điểm, lỗi từng câu, bài sửa mẫu.
  Future<Map<String, dynamic>> gradeEssay({
    required EssayTask task,
    required String answer,
    required Level level,
  }) {
    return _generateJson(
      system:
          '''
You are a kind but precise TOEIC writing examiner for ${level.aiDescription}.
Grade the learner text for the task. Write all feedback in Vietnamese, except the English fixes.
- "score": 0-10 (task completion, organisation, grammar, vocabulary; expected length ${task.minWords}-${task.maxWords} words).
- "levelEstimate": the CEFR level the writing shows (A1, A2, B1, B2 or C1).
- "comment": 2-3 sentences of overall feedback in Vietnamese.
- "strengths": 1-3 things done well, in Vietnamese.
- "errors": up to 8 most important mistakes: "original" (learner words), "fix" (corrected English), "why" (short Vietnamese).
- "improved": a corrected, slightly improved version of the WHOLE text that keeps the learner ideas, about one CEFR level above ${level.cefr}.''',
      temperature: 0.2,
      contents: [
        {
          'role': 'user',
          'parts': [
            {
              'text':
                  'Task: ${task.task}\n'
                  '${task.email.isNotEmpty ? 'Email:\n${task.email}\n' : ''}'
                  'Learner text:\n$answer',
            },
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'score': {'type': 'INTEGER'},
          'levelEstimate': {'type': 'STRING'},
          'comment': {'type': 'STRING'},
          'strengths': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'errors': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'original': {'type': 'STRING'},
                'fix': {'type': 'STRING'},
                'why': {'type': 'STRING'},
              },
              'required': ['original', 'fix', 'why'],
            },
          },
          'improved': {'type': 'STRING'},
        },
        'required': [
          'score',
          'levelEstimate',
          'comment',
          'strengths',
          'errors',
          'improved',
        ],
      },
    );
  }

  /// Chấm một lần shadowing: người học nghe [sentence] rồi nói lại.
  /// Trả về {heard, accuracy (0-100), fluency (0-10), intonation (0-10),
  /// speed ('slow'|'ok'|'fast'), missed (từ đọc sai/thiếu), tip (tiếng Việt)}.
  Future<Map<String, dynamic>> gradeShadowing({
    required String sentence,
    required Uint8List wav,
  }) {
    return _generateJson(
      system:
          '''
You are an English speaking coach for ${Level.current.aiDescription} who is doing "shadowing":
they heard the sentence "$sentence" and repeated it. Listen to the audio and judge it.
- "heard": what you actually heard, in English.
- "accuracy": 0-100, how many words were pronounced clearly and correctly.
- "fluency": 0-10, smoothness without long pauses or restarts.
- "intonation": 0-10, natural stress, rhythm and rising/falling tone compared with a native speaker.
- "speed": "slow", "ok" or "fast" compared with natural speech.
- "missed": words that were missing or mispronounced (from the target sentence).
- "tip": one or two short, concrete tips in Vietnamese (max 35 words), e.g. which word to stress or link.
If the audio is silent or unclear: heard = "", accuracy = 0, fluency = 0, intonation = 0.''',
      temperature: 0.1,
      contents: [
        {
          'role': 'user',
          'parts': [
            {
              'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wav)},
            },
            {'text': 'Target sentence: $sentence'},
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'heard': {'type': 'STRING'},
          'accuracy': {'type': 'INTEGER'},
          'fluency': {'type': 'INTEGER'},
          'intonation': {'type': 'INTEGER'},
          'speed': {'type': 'STRING'},
          'missed': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'tip': {'type': 'STRING'},
        },
        'required': ['heard', 'accuracy', 'fluency', 'intonation', 'speed', 'missed', 'tip'],
      },
    );
  }

  /// Tạo một đề TOEIC mini 10 câu, đủ Part 1 đến Part 7.
  Future<List<ToeicItem>> makeToeicSet({
    required Level level,
    required List<String> learnedWords,
  }) async {
    final j = await _generateJson(
      system:
          '''
You write a mini TOEIC Listening & Reading practice set for ${level.aiDescription}
(CEFR ${level.cefr}; keep language a little easier than the real test at A1-A2).
Make exactly 10 items in this order of "part": 1, 2, 2, 3, 4, 5, 5, 6, 7, 7.
All English must be natural and about everyday work or life. Vary topics and the answer index.
Fields of each item:
- "part": 1-7.
- "scene": Part 1 only: 3-5 emoji that show the photo, then " - " and a short Vietnamese caption
  that does NOT give away the answer wording (e.g. "👩‍💼💻☕ - Một người phụ nữ trong văn phòng"). Else "".
- "audio": the English text the app reads aloud. Part 1: empty (options are read). Part 2: the question
  or statement. Part 3: a conversation of 3-5 turns, each line starting "Man:" or "Woman:". Part 4: a short
  talk of 40-70 words. Parts 5-7: empty.
- "passage": Part 6: a short email or notice (40-70 words) with exactly one blank written "_____".
  Part 7: a short text (50-90 words: ad, email, notice, chat). Else "".
- "question": the question in English. Part 1: "Which statement best describes the picture?".
  Part 2: "Choose the best response.". Part 5: the sentence with one blank "_____". Part 6: "Choose the best
  word or phrase for the blank.".
- "options": Part 2 has exactly 3 options; every other part has exactly 4. Part 1 options are short statements.
- "answer": index of the correct option (0-based).
- "explainVi": short Vietnamese explanation, quote the key words; give the Vietnamese meaning of the key phrase.
When natural, use some of these words the learner studied: ${learnedWords.take(30).join(', ')}.''',
      temperature: 1.0,
      contents: [
        {
          'role': 'user',
          'parts': [
            {'text': 'Create a new mini TOEIC set.'},
          ],
        },
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'items': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'part': {'type': 'INTEGER'},
                'scene': {'type': 'STRING'},
                'audio': {'type': 'STRING'},
                'passage': {'type': 'STRING'},
                'question': {'type': 'STRING'},
                'options': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                },
                'answer': {'type': 'INTEGER'},
                'explainVi': {'type': 'STRING'},
              },
              'required': ['part', 'scene', 'audio', 'passage', 'question', 'options', 'answer', 'explainVi'],
            },
          },
        },
        'required': ['items'],
      },
    );
    final items = ToeicItem.listFromJson(j['items'] as List? ?? const []);
    if (items.length < 5) {
      throw GeminiException('AI tạo đề chưa đạt. Bấm thử lại nhé.');
    }
    return items;
  }
}

/// Một câu trong đề TOEIC mini.
class ToeicItem {
  final int part;
  final String scene, audio, passage, question, explainVi;
  final List<String> options;
  final int answer;
  const ToeicItem({
    required this.part,
    this.scene = '',
    this.audio = '',
    this.passage = '',
    required this.question,
    required this.options,
    required this.answer,
    this.explainVi = '',
  });

  bool get isListening => part <= 4;

  /// Part 1-2: đáp án chỉ được đọc to, không in ra trước khi trả lời.
  bool get optionsHidden => part <= 2;

  static const partNames = {
    1: 'Mô tả tranh',
    2: 'Hỏi - đáp',
    3: 'Hội thoại ngắn',
    4: 'Bài nói ngắn',
    5: 'Điền vào câu',
    6: 'Điền vào đoạn văn',
    7: 'Đọc hiểu',
  };
  String get partName => partNames[part] ?? '';

  Map<String, dynamic> toJson() => {
        'part': part,
        'scene': scene,
        'audio': audio,
        'passage': passage,
        'question': question,
        'options': options,
        'answer': answer,
        'explainVi': explainVi,
      };

  static ToeicItem? fromJson(Map<String, dynamic> j) {
    final part = (j['part'] as num?)?.toInt() ?? 0;
    final options = [for (final o in (j['options'] as List? ?? const [])) '$o'];
    final need = part == 2 ? 3 : 4;
    if (part < 1 || part > 7 || options.length != need) return null;
    final audio = '${j['audio'] ?? ''}'.trim();
    if ((part == 2 || part == 3 || part == 4) && audio.isEmpty) return null;
    return ToeicItem(
      part: part,
      scene: '${j['scene'] ?? ''}'.trim(),
      audio: audio,
      passage: '${j['passage'] ?? ''}'.trim(),
      question: '${j['question'] ?? ''}'.trim(),
      options: options,
      answer: ((j['answer'] as num?)?.toInt() ?? 0).clamp(0, need - 1),
      explainVi: '${j['explainVi'] ?? ''}',
    );
  }

  static List<ToeicItem> listFromJson(List<dynamic> list) => [
        for (final e in list)
          if (e is Map<String, dynamic>) ?fromJson(e)
      ]..sort((a, b) => a.part.compareTo(b.part));
}

class PassageQuestion {
  final String q;
  final List<String> options;
  final int answer;
  final String explainVi;
  PassageQuestion(this.q, this.options, this.answer, this.explainVi);
}

class Passage {
  final String title, text, translationVi;
  final List<PassageQuestion> questions;
  final List<(String, String)> vocab;
  Passage(
    this.title,
    this.text,
    this.translationVi,
    this.questions,
    this.vocab,
  );

  factory Passage.fromJson(Map<String, dynamic> j) => Passage(
    j['title'] as String? ?? '',
    j['text'] as String? ?? '',
    j['translationVi'] as String? ?? '',
    [
      for (final q in (j['questions'] as List? ?? []))
        if ((q['options'] as List?)?.length == 4)
          PassageQuestion(
            q['q'] as String? ?? '',
            (q['options'] as List).map((o) => '$o').toList(),
            ((q['answer'] as num?)?.toInt() ?? 0).clamp(0, 3),
            q['explainVi'] as String? ?? '',
          ),
    ],
    [
      for (final v in (j['vocab'] as List? ?? []))
        ('${v['word'] ?? ''}', '${v['meaningVi'] ?? ''}'),
    ],
  );
}

class EssayTask {
  final String task, taskVi, email;
  final List<String> hintsVi;
  final int minWords, maxWords;
  EssayTask({
    required this.task,
    required this.taskVi,
    required this.email,
    required this.hintsVi,
    required this.minWords,
    required this.maxWords,
  });
}
