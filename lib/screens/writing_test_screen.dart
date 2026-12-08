import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';

enum _Kind { fill, translate, free }

class _Q {
  final _Kind kind;
  final Word word;
  final List<Word> freeWords; // chỉ dùng cho câu viết tự do
  _Q(this.kind, this.word, [this.freeWords = const []]);
}

/// Test viết: điền từ + dịch từ (chấm trên máy), cuối bài viết 2-3 câu cho AI chấm.
class WritingTestScreen extends StatefulWidget {
  final List<Word> pool;
  const WritingTestScreen({super.key, required this.pool});

  @override
  State<WritingTestScreen> createState() => _WritingTestScreenState();
}

class _WritingTestScreenState extends State<WritingTestScreen> {
  final _rnd = Random();
  late final List<_Q> _qs;
  int _i = 0;
  int _score = 0;
  int? _attemptId;
  String? _result;
  bool _grading = false;
  final _input = TextEditingController();

  _Q get _q => _qs[_i];

  @override
  void initState() {
    super.initState();
    final words = widget.pool.take(8).toList();
    _qs = [
      for (final w in words) _Q(_rnd.nextBool() ? _Kind.fill : _Kind.translate, w),
      _Q(_Kind.free, words.first, widget.pool.take(3).toList()),
    ];
    AppDb.instance.startAttempt('writing', _qs.length).then((id) => _attemptId = id);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// Câu ví dụ với từ cần điền bị che đi (cả dạng chia: postponed, tourists...).
  String _blanked(Word w) => w.exampleEn.replaceAllMapped(
      RegExp('${RegExp.escape(w.word)}\\w*', caseSensitive: false), (_) => '_____');

  List<String> _acceptedForms(Word w) {
    final forms = RegExp('${RegExp.escape(w.word)}\\w*', caseSensitive: false)
        .allMatches(w.exampleEn)
        .map((m) => m.group(0)!.toLowerCase())
        .toList();
    return [w.word.toLowerCase(), ...forms];
  }

  String get _freeTask =>
      'Write 2-3 sentences about your day or your work. Use these words: '
      '${_q.freeWords.map((w) => w.word).join(', ')}.';

  Future<void> _check() async {
    final answer = _input.text.trim();
    if (answer.isEmpty) return;
    final w = _q.word;
    if (_q.kind == _Kind.free) {
      setState(() => _grading = true);
      try {
        final r = await GeminiService.instance.gradeWriting(
          task: _freeTask,
          requiredWords: _q.freeWords.map((w) => w.word).toList(),
          answer: answer,
        );
        final score = (r['score'] as num).toInt();
        final errors = (r['errors'] as List<dynamic>).cast<String>();
        if (score >= 6) _score++;
        if (_attemptId != null) {
          await AppDb.instance.saveTestItem(_attemptId!, w.id, 'free', _freeTask,
              answer, score >= 6, '$score/10 · ${r['comment']}');
        }
        setState(() => _result = 'Điểm: $score/10\n${r['comment']}\n'
            '${errors.map((e) => '• $e').join('\n')}\n\nBài sửa:\n${r['corrected']}');
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
        }
      } finally {
        if (mounted) setState(() => _grading = false);
      }
      return;
    }
    final ok = _acceptedForms(w).contains(answer.toLowerCase());
    if (ok) _score++;
    if (!ok) await AppDb.instance.recordAnswer(w, false);
    if (_attemptId != null) {
      await AppDb.instance.saveTestItem(_attemptId!, w.id, _q.kind.name,
          _q.kind == _Kind.fill ? _blanked(w) : w.meaningVi, answer, ok);
    }
    setState(() => _result = ok ? '✅ Đúng rồi!' : '❌ Đáp án: ${w.word}\n${w.exampleEn}');
  }

  Future<void> _next() async {
    if (_i + 1 < _qs.length) {
      setState(() {
        _i++;
        _result = null;
        _input.clear();
      });
      return;
    }
    if (_attemptId != null) await AppDb.instance.finishAttempt(_attemptId!, _score);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Kết quả Writing'),
        content: Text('Bạn đạt $_score / ${_qs.length} câu.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final w = _q.word;
    final theme = Theme.of(context);
    final (String title, String prompt, String hint) = switch (_q.kind) {
      _Kind.fill => ('Điền từ còn thiếu', _blanked(w), w.exampleVi),
      _Kind.translate => ('Viết từ tiếng Anh có nghĩa là', w.meaningVi, '(${w.pos})'),
      _Kind.free => ('Viết 2-3 câu (AI chấm)', _freeTask, 'Dùng đủ cả 3 từ nhé.'),
    };
    return Scaffold(
      appBar: AppBar(title: Text('Writing · ${_i + 1}/${_qs.length}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Text(prompt, style: theme.textTheme.headlineSmall),
          Text(hint, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            enabled: _result == null && !_grading,
            autocorrect: false,
            minLines: _q.kind == _Kind.free ? 4 : 1,
            maxLines: _q.kind == _Kind.free ? 8 : 1,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          if (_grading) const LinearProgressIndicator(),
          if (_result == null && !_grading)
            FilledButton(onPressed: _check, child: const Text('Kiểm tra')),
          if (_result != null) ...[
            const SizedBox(height: 16),
            Text(_result!, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _next,
              child: Text(_i + 1 < _qs.length ? 'Câu tiếp' : 'Xem kết quả'),
            ),
          ],
        ],
      ),
    );
  }
}
