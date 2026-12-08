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
