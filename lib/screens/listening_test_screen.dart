import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/media_service.dart';

/// Test nghe: app đọc từ, bạn gõ lại hoặc chọn nghĩa. Chấm ngay trên máy.
class ListeningTestScreen extends StatefulWidget {
  final List<Word> pool;
  const ListeningTestScreen({super.key, required this.pool});

  @override
  State<ListeningTestScreen> createState() => _ListeningTestScreenState();
}

class _ListeningTestScreenState extends State<ListeningTestScreen> {
  final _rnd = Random();
  late final List<Word> _qs = widget.pool.take(10).toList();
  late final List<bool> _isDictation =
      List.generate(_qs.length, (_) => _rnd.nextBool());
  int _i = 0;
  int _score = 0;
  int? _attemptId;
  List<String> _choices = [];
  String? _result; // null = chưa trả lời
  final _input = TextEditingController();

  Word get _w => _qs[_i];

  @override
  void initState() {
    super.initState();
    AppDb.instance.startAttempt('listening', _qs.length).then((id) => _attemptId = id);
    _setup();
  }

  @override
  void dispose() {
    MediaService.instance.stop();
    _input.dispose();
    super.dispose();
  }

  Future<void> _setup() async {
    final others = widget.pool.where((w) => w.id != _w.id).toList()..shuffle(_rnd);
    _choices = [_w.meaningVi, ...others.take(3).map((w) => w.meaningVi)]..shuffle(_rnd);
    _input.clear();
    _result = null;
    setState(() {});
    await MediaService.instance.ensureMedia(_w);
    MediaService.instance.playWord(_w);
  }

  Future<void> _check(String answer) async {
    final ok = _isDictation[_i]
        ? answer.trim().toLowerCase() == _w.word.toLowerCase()
        : answer == _w.meaningVi;
    if (ok) _score++;
    if (!ok) await AppDb.instance.recordAnswer(_w, false);
    if (_attemptId != null) {
      await AppDb.instance.saveTestItem(_attemptId!, _w.id,
          _isDictation[_i] ? 'dictation' : 'meaning', _w.word, answer, ok);
    }
    setState(() => _result = ok
        ? '✅ Đúng rồi!'
        : '❌ Đáp án: ${_w.word} = ${_w.meaningVi}');
  }

  Future<void> _next() async {
    if (_i + 1 < _qs.length) {
      _i++;
      _setup();
      return;
    }
    if (_attemptId != null) await AppDb.instance.finishAttempt(_attemptId!, _score);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Kết quả Listening'),
        content: Text('Bạn đúng $_score / ${_qs.length} câu.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dictation = _isDictation[_i];
    return Scaffold(
      appBar: AppBar(title: Text('Listening · ${_i + 1}/${_qs.length}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(dictation ? 'Nghe và gõ lại từ bạn nghe được' : 'Nghe và chọn nghĩa đúng',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          Center(
            child: IconButton.filled(
              iconSize: 56,
              icon: const Icon(Icons.volume_up),
              onPressed: () => MediaService.instance.playWord(_w),
            ),
          ),
          TextButton(
            onPressed: () => MediaService.instance.speak(_w.word),
            child: const Text('Nghe giọng máy đọc chậm'),
          ),
          const SizedBox(height: 16),
          if (dictation) ...[
            TextField(
              controller: _input,
              enabled: _result == null,
              autocorrect: false,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'Gõ từ tiếng Anh'),
              onSubmitted: _result == null ? _check : null,
            ),
            const SizedBox(height: 8),
            if (_result == null)
              FilledButton(onPressed: () => _check(_input.text), child: const Text('Kiểm tra')),
          ] else
            for (final c in _choices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: OutlinedButton(
                  onPressed: _result == null ? () => _check(c) : null,
                  child: Text(c),
                ),
              ),
          if (_result != null) ...[
            const SizedBox(height: 16),
            Text(_result!, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            FilledButton(onPressed: _next, child: const Text('Câu tiếp')),
          ],
        ],
      ),
    );
  }
}
