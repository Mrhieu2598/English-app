import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/level.dart';
import '../services/media_service.dart';
import '../theme.dart';

/// Bài nghe / đọc đoạn văn dài do AI tạo theo trình độ, kèm câu hỏi kiểu TOEIC.
/// [kind] = 'listening' hoặc 'reading'.
class PassageScreen extends StatefulWidget {
  final String kind;
  const PassageScreen({super.key, required this.kind});

  @override
  State<PassageScreen> createState() => _PassageScreenState();
}

class _PassageScreenState extends State<PassageScreen> {
  bool get _listening => widget.kind == 'listening';
  Color get _color => _listening ? AppColors.blue : AppColors.green;

  final _level = Level.current;
  Passage? _p;
  String? _error;
  bool _loading = true;
  List<int?> _answers = [];
  bool _submitted = false;
  bool _showText = false;
  bool _showVi = false;

  // Trình phát: đọc từng câu để tạm dừng / đọc tiếp được.
  List<String> _sentences = [];
  int _cur = 0;
  bool _playing = false;
  double _rate = 0.42;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _playing = false;
    MediaService.instance.stop();
    super.dispose();
  }

  Future<void> _load() async {
    _pause();
    setState(() {
      _loading = true;
      _error = null;
      _p = null;
    });
    try {
      final learned =
          (await AppDb.instance.learnedWords()).map((w) => w.word).toList()
            ..shuffle();
      final p = await GeminiService.instance.makePassage(
        kind: widget.kind,
        level: _level,
        learnedWords: learned,
      );
      if (!mounted) return;
      setState(() {
        _p = p;
        _answers = List.filled(p.questions.length, null);
        _submitted = false;
        _showText = !_listening;
        _showVi = false;
        _sentences = splitSentences(p.text);
        _cur = 0;
        _loading = false;
      });
      if (_listening) _play();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  /// Tách đoạn văn thành câu (giữ dấu câu).
  static List<String> splitSentences(String text) => text
      .split(RegExp(r'(?<=[.!?])\s+|\n+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<void> _play() async {
    if (_playing || _sentences.isEmpty) return;
    if (_cur >= _sentences.length) _cur = 0;
    setState(() => _playing = true);
    while (_playing && mounted && _cur < _sentences.length) {
      final done = await MediaService.instance.speakAndWait(
        _sentences[_cur],
        rate: _rate,
      );
      if (!done || !_playing || !mounted) break;
      setState(() => _cur++);
    }
    if (mounted) {
      setState(() {
        _playing = false;
        if (_cur >= _sentences.length) _cur = 0;
      });
    }
  }

  void _pause() {
    if (!_playing) return;
    _playing = false;
    MediaService.instance.stop();
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    final p = _p!;
    _pause();
    var score = 0;
    for (var i = 0; i < p.questions.length; i++) {
      final q = p.questions[i];
      if (_answers[i] == q.answer) {
        score++;
      } else {
        AppDb.instance.addSentenceMistake(q.q, q.options[q.answer], 'test', note: q.explainVi);
      }
    }
    setState(() {
      _submitted = true;
      _showText = true;
    });
    final id = await AppDb.instance.startAttempt(
      '${widget.kind}-passage',
      p.questions.length,
    );
    await AppDb.instance.finishAttempt(id, score);
  }

  int get _score {
    final p = _p!;
    var s = 0;
    for (var i = 0; i < p.questions.length; i++) {
      if (_answers[i] == p.questions[i].answer) s++;
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_listening ? 'Nghe đoạn văn' : 'Đọc đoạn văn'),
        actions: [
          if (!_loading)
            IconButton(
              key: const Key('passage-new'),
              tooltip: 'Bài khác',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _load,
            ),
        ],
      ),
      body: _loading
          ? _Loading(color: _color, listening: _listening, level: _level)
          : _error != null
          ? ErrorRetry(message: _error!, onRetry: _load)
          : _body(),
    );
  }

  Widget _body() {
    final p = _p!;
    final allAnswered = !_answers.contains(null);
    return ListView(
      key: const Key('passage-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _Chip('Trình độ ${_level.cefr}', _color),
            _Chip('${p.text.split(RegExp(r'\s+')).length} từ', _color),
            _Chip('${p.questions.length} câu hỏi', _color),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          p.title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        if (_listening) _player(),
        if (_listening && !_showText)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('passage-show-text'),
              onPressed: () => setState(() => _showText = true),
              icon: const Icon(Icons.visibility_rounded),
              label: const Text(
                'Xem lời (nên nghe trước, làm bài xong rồi xem)',
              ),
            ),
          ),
        if (_showText) _textCard(p),
        const SizedBox(height: 18),
        const Text(
          'Câu hỏi',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < p.questions.length; i++)
          _question(i, p.questions[i]),
        const SizedBox(height: 8),
        if (!_submitted)
          FilledButton.icon(
            key: const Key('passage-submit'),
            style: FilledButton.styleFrom(backgroundColor: _color),
            onPressed: allAnswered ? _submit : null,
            icon: const Icon(Icons.check_rounded),
            label: Text(allAnswered ? 'Nộp bài' : 'Trả lời hết các câu để nộp'),
          )
        else ...[
          ResultBanner(
            key: const Key('passage-result'),
            ok: _score * 2 >= p.questions.length,
            text:
                'Đúng $_score/${p.questions.length} câu. '
                '${_score == p.questions.length ? 'Xuất sắc! 🎉' : 'Xem giải thích bên trên rồi nghe/đọc lại nhé.'}',
          ),
          const SizedBox(height: 16),
          if (p.vocab.isNotEmpty) _vocabCard(p),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Làm bài khác'),
          ),
        ],
      ],
    );
  }

  Widget _player() {
    final n = _sentences.length;
    return GradientCard(
      gradient: const LinearGradient(colors: [AppColors.blue, AppColors.teal]),
      child: Column(
        children: [
          Row(
            children: [
              Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: IconButton(
                  key: const Key('passage-play'),
                  iconSize: 40,
                  color: AppColors.blue,
                  icon: Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  onPressed: _playing ? _pause : _play,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _playing
                          ? 'Đang đọc…'
                          : (_cur == 0 ? 'Bấm để nghe' : 'Tạm dừng'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Câu ${(_cur + (_playing ? 1 : 0)).clamp(0, n)}/$n',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    RoundProgress(
                      value: n == 0 ? 0 : _cur / n,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Nghe lại từ đầu',
                color: Colors.white,
                icon: const Icon(Icons.replay_rounded),
                onPressed: () {
                  _pause();
                  setState(() => _cur = 0);
                  _play();
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<double>(
            style: SegmentedButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              foregroundColor: Colors.white,
              selectedBackgroundColor: Colors.white,
              selectedForegroundColor: AppColors.blue,
              side: const BorderSide(color: Colors.white),
            ),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0.32, label: Text('Chậm')),
              ButtonSegment(value: 0.42, label: Text('Vừa')),
              ButtonSegment(value: 0.52, label: Text('Nhanh')),
            ],
            selected: {_rate},
            onSelectionChanged: (v) => setState(() => _rate = v.first),
          ),
        ],
      ),
    );
  }

  Widget _textCard(Passage p) {
    return Container(
      key: const Key('passage-text'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_listening)
            Text.rich(
              TextSpan(
                children: [
                  for (var i = 0; i < _sentences.length; i++)
                    TextSpan(
                      text: '${_sentences[i]} ',
                      style: TextStyle(
                        backgroundColor: _playing && i == _cur
                            ? AppColors.yellow.withValues(alpha: 0.5)
                            : null,
                      ),
                    ),
                ],
              ),
              style: const TextStyle(fontSize: 17, height: 1.5),
            )
          else
            SelectableText(
              p.text,
              style: const TextStyle(fontSize: 17, height: 1.55),
            ),
          if (!_listening)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _playing ? _pause : _play,
                icon: Icon(
                  _playing ? Icons.stop_rounded : Icons.volume_up_rounded,
                ),
                label: Text(_playing ? 'Dừng đọc' : 'Nghe bài đọc'),
              ),
            ),
          if (_submitted || !_listening) ...[
            const Divider(height: 24),
            InkWell(
              key: const Key('passage-translate'),
              onTap: () => setState(() => _showVi = !_showVi),
              child: Row(
                children: [
                  Icon(
                    _showVi
                        ? Icons.expand_less_rounded
                        : Icons.translate_rounded,
                    color: _color,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _showVi ? 'Ẩn bản dịch' : 'Xem bản dịch tiếng Việt',
                    style: TextStyle(
                      color: _color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (_showVi)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  p.translationVi,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _question(int i, PassageQuestion q) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${i + 1}. ${q.q}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (var j = 0; j < q.options.length; j++) _option(i, j, q),
          if (_submitted && q.explainVi.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '💡 ${q.explainVi}',
                style: const TextStyle(color: Colors.black54),
              ),
            ),
        ],
      ),
    );
  }

  Widget _option(int i, int j, PassageQuestion q) {
    final picked = _answers[i] == j;
    Color border = Colors.black12;
    Color? fill;
    IconData? icon;
    if (_submitted) {
      if (j == q.answer) {
        border = AppColors.green;
        fill = AppColors.green.withValues(alpha: 0.12);
        icon = Icons.check_circle_rounded;
      } else if (picked) {
        border = AppColors.red;
        fill = AppColors.red.withValues(alpha: 0.1);
        icon = Icons.cancel_rounded;
      }
    } else if (picked) {
      border = _color;
      fill = _color.withValues(alpha: 0.12);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: fill ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border, width: 1.5),
        ),
        child: InkWell(
          key: Key('pq-$i-$j'),
          borderRadius: BorderRadius.circular(14),
          onTap: _submitted ? null : () => setState(() => _answers[i] = j),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Text(
                  '${String.fromCharCode(65 + j)}.',
                  style: TextStyle(fontWeight: FontWeight.w800, color: _color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    q.options[j],
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
                if (icon != null) Icon(icon, color: border, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _vocabCard(Passage p) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.yellow.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '📒 Từ hay trong bài',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          for (final (w, m) in p.vocab)
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.volume_up_rounded, size: 20),
                  onPressed: () => MediaService.instance.speak(w),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: w,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: '  ·  $m'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  const _Chip(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontWeight: FontWeight.w700),
    ),
  );
}

class _Loading extends StatelessWidget {
  final Color color;
  final bool listening;
  final Level level;
  const _Loading({
    required this.color,
    required this.listening,
    required this.level,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: color),
          const SizedBox(height: 16),
          Text(
            'AI đang soạn ${listening ? 'bài nghe' : 'bài đọc'} trình độ ${level.cefr}…',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
        ],
      ),
    ),
  );
}

/// Báo lỗi kèm nút thử lại (dùng chung cho bài đoạn văn và bài viết).
class ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorRetry({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('😕', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    ),
  );
}
