import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/media_service.dart';
import '../theme.dart';

/// Test nghe: app đọc từ, bạn gõ lại hoặc chọn nghĩa. Chấm ngay trên máy.
class ListeningTestScreen extends StatefulWidget {
  final List<Word> pool;
  final Random? random; // để test cố định thứ tự câu hỏi
  const ListeningTestScreen({super.key, required this.pool, this.random});

  @override
  State<ListeningTestScreen> createState() => _ListeningTestScreenState();
}

class _ListeningTestScreenState extends State<ListeningTestScreen> {
  late final Random _rnd = widget.random ?? Random();
  late final List<Word> _qs = widget.pool.take(10).toList();
  late final List<bool> _isDictation = List.generate(_qs.length, (_) => _rnd.nextBool());
  int _i = 0;
  int _score = 0;
  int? _attemptId;
  List<String> _choices = [];
  String? _picked;
  bool? _ok; // null = chưa trả lời
  final _input = TextEditingController();

  Word get _w => _qs[_i];
  static const _color = AppColors.blue;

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
    final w = _w;
    // Đáp án nhiễu: nghĩa khác nhau, không trùng nghĩa đúng.
    final others = widget.pool
        .where((x) => x.id != w.id && x.meaningVi != w.meaningVi)
        .map((x) => x.meaningVi)
        .toSet()
        .toList()
      ..shuffle(_rnd);
    setState(() {
      _choices = [w.meaningVi, ...others.take(3)]..shuffle(_rnd);
      _input.clear();
      _ok = null;
      _picked = null;
    });
    await MediaService.instance.ensureMedia(w);
    if (mounted && w == _w) MediaService.instance.playWord(w);
  }

  Future<void> _check(String answer) async {
    if (_ok != null) return;
    if (_isDictation[_i] && answer.trim().isEmpty) return;
    final ok = _isDictation[_i]
        ? answer.trim().toLowerCase() == _w.word.toLowerCase()
        : answer == _w.meaningVi;
    setState(() {
      _ok = ok;
      _picked = answer;
      if (ok) _score++;
    });
    if (!ok) {
      await AppDb.instance.recordAnswer(_w, false);
      await AppDb.instance.addWordMistake(_w, 'test');
    }
    if (_attemptId != null) {
      await AppDb.instance.saveTestItem(_attemptId!, _w.id,
          _isDictation[_i] ? 'dictation' : 'meaning', _w.word, answer, ok);
    }
  }

  Future<void> _next() async {
    if (_i + 1 < _qs.length) {
      _i++;
      _setup();
      return;
    }
    if (_attemptId != null) await AppDb.instance.finishAttempt(_attemptId!, _score);
    if (!mounted) return;
    final pct = _score / _qs.length;
    await showResultDialog(
      context,
      emoji: pct >= 0.8 ? '🏆' : pct >= 0.5 ? '👍' : '💪',
      title: 'Kết quả Listening',
      message: 'Bạn đúng $_score / ${_qs.length} câu.',
    );
    if (mounted) Navigator.of(context).pop();
  }

  Color _choiceColor(String c) {
    if (_ok == null) return _color;
    if (c == _w.meaningVi) return AppColors.green;
    if (c == _picked) return AppColors.red;
    return Colors.black26;
  }

  @override
  Widget build(BuildContext context) {
    final dictation = _isDictation[_i];
    return Scaffold(
      appBar: AppBar(
        title: const Text('🎧 Listening'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_i + 1}/${_qs.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: _color)),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: RoundProgress(value: (_i + 1) / _qs.length, color: _color),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GradientCard(
            gradient: const LinearGradient(colors: [AppColors.blue, AppColors.teal]),
            child: Column(
              children: [
                Text(dictation ? 'Nghe và gõ lại từ' : 'Nghe và chọn nghĩa đúng',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 16),
                IconButton.filled(
                  key: const Key('listen-play'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _color,
                    padding: const EdgeInsets.all(20),
                  ),
                  iconSize: 48,
                  icon: const Icon(Icons.volume_up_rounded),
                  onPressed: () => MediaService.instance.playWord(_w),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  icon: const Icon(Icons.slow_motion_video_rounded),
                  onPressed: () => MediaService.instance.speak(_w.word),
                  label: const Text('Nghe chậm'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (dictation) ...[
            TextField(
              key: const Key('listen-input'),
              controller: _input,
              enabled: _ok == null,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(hintText: 'Gõ từ tiếng Anh'),
              onSubmitted: _check,
            ),
            const SizedBox(height: 12),
            if (_ok == null)
              FilledButton(
                key: const Key('listen-check'),
                style: FilledButton.styleFrom(backgroundColor: _color),
                onPressed: () => _check(_input.text),
                child: const Text('Kiểm tra'),
              ),
          ] else
            for (final (i, c) in _choices.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: OutlinedButton(
                  key: Key('choice-$i'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _choiceColor(c),
                    side: BorderSide(color: _choiceColor(c), width: 1.5),
                    backgroundColor: _ok != null && c == _w.meaningVi
                        ? AppColors.green.withValues(alpha: 0.1)
                        : Colors.white,
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () => _check(c),
                  child: Text(c),
                ),
              ),
          if (_ok != null) ...[
            const SizedBox(height: 16),
            ResultBanner(
              ok: _ok!,
              text: _ok! ? 'Đúng rồi! ${_w.word} = ${_w.meaningVi}' : 'Đáp án: ${_w.word} = ${_w.meaningVi}',
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('listen-next'),
              onPressed: _next,
              child: Text(_i + 1 < _qs.length ? 'Câu tiếp' : 'Xem kết quả'),
            ),
          ],
        ],
      ),
    );
  }
}
