import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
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
          {'text': system}
        ]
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
                'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
            body: body,
          )
          .timeout(const Duration(seconds: 40));
      final text = utf8.decode(r.bodyBytes);
      if (r.statusCode == 404) {
        // Google thường gợi ý model thay thế: "...use models/xxx ..."
        final hint = RegExp(r'models/([a-z0-9.\-]+)').allMatches(text)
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
      final out = data['candidates']?[0]?['content']?['parts']?[0]?['text'] as String?;
      if (out == null) throw GeminiException('Gemini không trả lời. Thử lại nhé.');
      return jsonDecode(out) as Map<String, dynamic>;
    }
    throw GeminiException(
        '$lastError Không tìm được model Gemini nào dùng được. Vào Cài đặt nhập tên model mới (xem ở aistudio.google.com).');
  }

  static String _friendlyError(int code, String body) {
    String msg = body;
    try {
      msg = (jsonDecode(body)['error']['message'] as String?) ?? body;
    } catch (_) {}
    if (code == 400 && msg.contains('API key')) {
      return 'Gemini API key không đúng. Vào Cài đặt kiểm tra lại key.';
    }
    if (code == 403) return 'Key không có quyền dùng Gemini (403). Kiểm tra key trong AI Studio.';
    if (code == 429) return 'Hết lượt miễn phí tạm thời (429). Đợi một lúc rồi thử lại.';
    if (code >= 500) return 'Máy chủ Gemini đang bận ($code). Thử lại sau ít phút.';
    return 'Gemini báo lỗi $code: $msg';
  }

  /// Một lượt hội thoại. Trả về câu trả lời và ghi chú sửa lỗi (nếu có).
  Future<ChatMessage> chat({
    required String scenario,
    required List<ChatMessage> history,
    required List<String> learnedWords,
  }) async {
    final system = '''
You are a friendly English conversation partner for a Vietnamese learner
at TOEIC 300-400 level (A2). Role-play this situation: $scenario.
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
            {'text': m.text}
          ]
        }
    ];
    final j = await _generateJson(system: system, contents: contents, schema: {
      'type': 'OBJECT',
      'properties': {
        'reply': {'type': 'STRING'},
        'correction': {'type': 'STRING'},
      },
      'required': ['reply', 'correction'],
    });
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
      system: '''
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
              'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wav)}
            },
            {'text': 'Target word: $word'}
          ]
        }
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
  Future<Map<String, dynamic>> reviewConversation(List<ChatMessage> transcript) {
    final text = transcript
        .map((m) => '${m.role == 'user' ? 'Learner' : 'AI'}: ${m.text}')
        .join('\n');
    return _generateJson(
      system: '''
You review a spoken English conversation of a Vietnamese learner (A2 level).
The transcript was produced by speech recognition, so ignore punctuation and
capitalisation. List up to 6 of the learner's most useful mistakes.
For each item: "said" (what the learner said), "better" (natural correct English),
"why" (short explanation in Vietnamese). Then "summary": 1-2 encouraging sentences in Vietnamese.''',
      temperature: 0.2,
      contents: [
        {
          'role': 'user',
          'parts': [
            {'text': text}
          ]
        }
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
            }
          },
          'summary': {'type': 'STRING'},
        },
        'required': ['items', 'summary'],
      },
    );
  }

  /// Chấm bài viết tự do. Trả về điểm 0-10, nhận xét, lỗi và bài sửa.
  Future<Map<String, dynamic>> gradeWriting({
    required String task,
    required List<String> requiredWords,
    required String answer,
  }) {
    final system = '''
You grade short English writing by a Vietnamese learner at A2 level.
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
            {'text': answer}
          ]
        }
      ],
      schema: {
        'type': 'OBJECT',
        'properties': {
          'score': {'type': 'INTEGER'},
          'comment': {'type': 'STRING'},
          'errors': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'}
          },
          'corrected': {'type': 'STRING'},
        },
        'required': ['score', 'comment', 'errors', 'corrected'],
      },
    );
  }
}
