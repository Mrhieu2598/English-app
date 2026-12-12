import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';
import '../theme.dart';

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
  final Random? random; // để test cố định thứ tự câu hỏi
  const WritingTestScreen({super.key, required this.pool, this.random});

  @override
  State<WritingTestScreen> createState() => _WritingTestScreenState();
}

class _WritingTestScreenState extends State<WritingTestScreen> {
  late final Random _rnd = widget.random ?? Random();
  late final List<_Q> _qs;
  int _i = 0;
  int _score = 0;
  int? _attemptId;
  String? _result;
  bool? _ok;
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
        setState(() {
          _ok = score >= 6;
          _result = 'Điểm: $score/10\n${r['comment']}\n'
              '${errors.map((e) => '• $e').join('\n')}\n\nBài sửa:\n${r['corrected']}';
        });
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
    if (!ok) {
      await AppDb.instance.recordAnswer(w, false);
      await AppDb.instance.addWordMistake(w, 'test');
    }
    if (_attemptId != null) {
      await AppDb.instance.saveTestItem(_attemptId!, w.id, _q.kind.name,
          _q.kind == _Kind.fill ? _blanked(w) : w.meaningVi, answer, ok);
    }
    setState(() {
      _ok = ok;
      _result = ok ? 'Đúng rồi!' : 'Đáp án: ${w.word}\n${w.exampleEn}';
    });
  }

  Future<void> _next() async {
    if (_i + 1 < _qs.length) {
      setState(() {
        _i++;
        _result = null;
        _ok = null;
        _input.clear();
      });
      return;
    }
    if (_attemptId != null) await AppDb.instance.finishAttempt(_attemptId!, _score);
    if (!mounted) return;
    final pct = _score / _qs.length;
    await showResultDialog(
      context,
      emoji: pct >= 0.8 ? '🏆' : pct >= 0.5 ? '👍' : '💪',
      title: 'Kết quả Writing',
      message: 'Bạn đạt $_score / ${_qs.length} câu.',
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final w = _q.word;
    final (String title, String prompt, String hint) = switch (_q.kind) {
      _Kind.fill => ('Điền từ còn thiếu', _blanked(w), w.exampleVi),
      _Kind.translate => ('Viết từ tiếng Anh có nghĩa là', w.meaningVi, '(${w.pos})'),
      _Kind.free => ('Viết 2-3 câu (AI chấm)', _freeTask, 'Dùng đủ cả 3 từ nhé.'),
    };
    const color = AppColors.orange;
    final isFree = _q.kind == _Kind.free;
    return Scaffold(
      appBar: AppBar(
        title: const Text('✍️ Writing'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_i + 1}/${_qs.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: color)),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: RoundProgress(value: (_i + 1) / _qs.length, color: color),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GradientCard(
            gradient: const LinearGradient(colors: [AppColors.orange, AppColors.pink]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Text(prompt,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: isFree ? 18 : 24,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(hint, style: const TextStyle(color: Colors.white, fontSize: 15)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            key: const Key('write-input'),
            controller: _input,
            enabled: _result == null && !_grading,
            autocorrect: false,
            enableSuggestions: isFree,
            style: const TextStyle(fontSize: 18),
            minLines: isFree ? 4 : 1,
            maxLines: isFree ? 8 : 1,
            decoration: InputDecoration(
              hintText: isFree ? 'Viết bằng tiếng Anh…' : 'Gõ từ tiếng Anh',
            ),
          ),
          const SizedBox(height: 12),
          if (_grading)
            const Column(
              children: [
                LinearProgressIndicator(),
                SizedBox(height: 8),
                Text('AI đang chấm bài…'),
              ],
            ),
          if (_result == null && !_grading)
            FilledButton(
              key: const Key('write-check'),
              style: FilledButton.styleFrom(backgroundColor: color),
              onPressed: _check,
              child: Text(isFree ? 'Gửi AI chấm' : 'Kiểm tra'),
            ),
          if (_result != null) ...[
            ResultBanner(ok: _ok ?? false, text: _result!),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('write-next'),
              onPressed: _next,
              child: Text(_i + 1 < _qs.length ? 'Câu tiếp' : 'Xem kết quả'),
            ),
          ],
        ],
      ),
    );
  }
}
