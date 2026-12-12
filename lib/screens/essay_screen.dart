import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/level.dart';
import '../services/media_service.dart';
import '../theme.dart';
import 'passage_screen.dart' show ErrorRetry;

/// Viết đoạn văn dài (email / nêu ý kiến) theo đề AI ra, AI chấm chi tiết.
class EssayScreen extends StatefulWidget {
  const EssayScreen({super.key});
  @override
  State<EssayScreen> createState() => _EssayScreenState();
}

class _EssayScreenState extends State<EssayScreen> {
  static const _color = AppColors.orange;
  final _level = Level.current;
  final _input = TextEditingController();
  EssayTask? _task;
  String? _error;
  bool _loading = true;
  bool _grading = false;
  bool _showVi = false;
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    MediaService.instance.stop();
    _input.dispose();
    super.dispose();
  }

  static int countWords(String s) =>
      RegExp(r"[A-Za-z0-9'’-]+").allMatches(s).length;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _showVi = false;
    });
    try {
      final t = await GeminiService.instance.makeEssayTask(_level);
      if (!mounted) return;
      setState(() {
        _task = t;
        _input.clear();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _grade() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _grading = true;
      _error = null;
    });
    try {
      final r = await GeminiService.instance.gradeEssay(
        task: _task!,
        answer: _input.text.trim(),
        level: _level,
      );
      final id = await AppDb.instance.startAttempt('essay', 10);
      await AppDb.instance.finishAttempt(
        id,
        (r['score'] as num?)?.toInt() ?? 0,
      );
      for (final e in (r['errors'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>()) {
        await AppDb.instance.addSentenceMistake(
            '${e['original'] ?? ''}', '${e['fix'] ?? ''}', 'test',
            note: '${e['why'] ?? ''}');
      }
      if (!mounted) return;
      setState(() => _result = r);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _grading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Viết đoạn văn'),
        actions: [
          if (!_loading)
            IconButton(
              tooltip: 'Đề khác',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _load,
            ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: _color),
                  const SizedBox(height: 16),
                  Text('AI đang ra đề trình độ ${_level.cefr}…'),
                ],
              ),
            )
          : _task == null
          ? ErrorRetry(message: _error ?? 'Lỗi', onRetry: _load)
          : _body(_task!),
    );
  }

  Widget _body(EssayTask t) {
    final n = countWords(_input.text);
    final enough = n >= t.minWords;
    final r = _result;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        GradientCard(
          gradient: const LinearGradient(
            colors: [AppColors.orange, AppColors.pink],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '✍️ Đề bài · ${_level.cefr} · ${t.minWords}-${t.maxWords} từ',
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.task,
                key: const Key('essay-task'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () => setState(() => _showVi = !_showVi),
                child: Text(
                  _showVi ? t.taskVi : 'Xem đề tiếng Việt ›',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        if (t.email.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.black12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '📧 Email cần trả lời',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  t.email,
                  style: const TextStyle(fontSize: 15, height: 1.45),
                ),
              ],
            ),
          ),
        ],
        if (t.hintsVi.isNotEmpty && r == null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.yellow.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '💡 Gợi ý',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final h in t.hintsVi) Text('• $h'),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          key: const Key('essay-input'),
          controller: _input,
          enabled: r == null && !_grading,
          minLines: 8,
          maxLines: 20,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: 'Viết bài của bạn bằng tiếng Anh ở đây…',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              '$n từ',
              key: const Key('essay-count'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: enough ? AppColors.green : Colors.black54,
              ),
            ),
            Text(
              ' / cần ${t.minWords}-${t.maxWords}',
              style: const TextStyle(color: Colors.black54),
            ),
            const Spacer(),
            if (n > 0)
              RoundProgressSmall(
                value: n / t.minWords,
                color: enough ? AppColors.green : _color,
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (r == null)
          FilledButton.icon(
            key: const Key('essay-submit'),
            style: FilledButton.styleFrom(backgroundColor: _color),
            onPressed: (n >= 10 && !_grading) ? _grade : null,
            icon: _grading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded),
            label: Text(
              _grading
                  ? 'AI đang chấm…'
                  : n < 10
                  ? 'Viết ít nhất 10 từ để chấm'
                  : 'Nộp bài cho AI chấm',
            ),
          )
        else
          _ResultView(result: r, onNew: _load),
      ],
    );
  }
}

/// Thanh tiến độ nhỏ cho số từ.
class RoundProgressSmall extends StatelessWidget {
  final double value;
  final Color color;
  const RoundProgressSmall({
    super.key,
    required this.value,
    required this.color,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 90,
    child: RoundProgress(value: value.clamp(0, 1), color: color),
  );
}

class _ResultView extends StatelessWidget {
  final Map<String, dynamic> result;
  final VoidCallback onNew;
  const _ResultView({required this.result, required this.onNew});

  @override
  Widget build(BuildContext context) {
    final score = (result['score'] as num?)?.toInt() ?? 0;
    final errors = (result['errors'] as List? ?? []).cast<Map>();
    final strengths = (result['strengths'] as List? ?? []).cast<Object>();
    final improved = '${result['improved'] ?? ''}';
    final c = score >= 7
        ? AppColors.green
        : (score >= 5 ? AppColors.orange : AppColors.red);
    return Column(
      key: const Key('essay-result'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c, width: 1.5),
          ),
          child: Row(
            children: [
              Text(
                '$score',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  color: c,
                ),
              ),
              Text('/10', style: TextStyle(fontSize: 18, color: c)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trình độ bài viết: ${result['levelEstimate'] ?? '?'}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text('${result['comment'] ?? ''}'),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (strengths.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            '👍 Làm tốt',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          for (final s in strengths) Text('• $s'),
        ],
        if (errors.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            '🔧 Cần sửa',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          for (final e in errors)
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '❌ ${e['original']}',
                      style: const TextStyle(
                        color: AppColors.red,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    Text(
                      '✅ ${e['fix']}',
                      style: const TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${e['why']}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (improved.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '✨ Bài sửa mẫu',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'Nghe',
                icon: const Icon(Icons.volume_up_rounded),
                onPressed: () => MediaService.instance.speak(improved),
              ),
              IconButton(
                tooltip: 'Sao chép',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: improved));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã sao chép bài mẫu')),
                  );
                },
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
            ),
            child: SelectableText(
              improved,
              style: const TextStyle(fontSize: 16, height: 1.5),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onNew,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Làm đề khác'),
        ),
      ],
    );
  }
}
