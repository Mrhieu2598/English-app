import 'package:material_ui/material_ui.dart';

import '../models.dart';

import 'dart:async';

import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/settings.dart';
import '../services/voice_recorder.dart';
import '../services/media_service.dart';
import '../services/speech_service.dart';
import '../theme.dart';

/// Lật lần lượt từng thẻ từ. Bấm "Nhớ rồi" / "Chưa nhớ" để ghi kết quả.
class LearnScreen extends StatefulWidget {
  final String title;
  final List<Word> words;
  const LearnScreen({super.key, required this.title, required this.words});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  int _i = 0;
  int _remembered = 0;
  bool _showMeaning = false;
  String? _heard;
  bool _listening = false;
  bool _busy = false;
  bool _recording = false;
  bool _grading = false;
  Map<String, dynamic>? _grade;
  Timer? _autoStop;

  Word get _w => widget.words[_i];

  /// Từ đã học rồi: ôn 4 mức. Từ mới: chỉ "Chưa nhớ" / "Nhớ rồi".
  bool get _reviewMode => _w.isLearned;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void dispose() {
    _autoStop?.cancel();
    MediaService.instance.stop();
    SpeechService.instance.stop();
    if (_recording) VoiceRecorder.instance.cancel();
    super.dispose();
  }

  Future<void> _prepare() async {
    if (widget.words.isEmpty) return;
    final w = _w;
    await MediaService.instance.ensureMedia(w);
    if (!mounted || w != _w) return; // đã sang từ khác
    setState(() {});
    MediaService.instance.playWord(w);
  }

  Future<void> _answer(bool remembered) =>
      _grade4(remembered ? AppDb.good : AppDb.again);

  /// Ghi kết quả ôn 4 mức (Quên / Khó / Nhớ / Dễ).
  Future<void> _grade4(int grade) async {
    if (_busy) return;
    _busy = true;
    try {
      await AppDb.instance.recordGrade(_w, grade);
      if (grade != AppDb.again) _remembered++;
      if (_i + 1 >= widget.words.length) {
        if (!mounted) return;
        await showResultDialog(
          context,
          emoji: '🎉',
          title: 'Xong rồi!',
          message:
              'Bạn đã đi hết ${widget.words.length} từ, nhớ được $_remembered từ.',
        );
        if (mounted) Navigator.of(context).pop();
        return;
      }
      setState(() {
        _i++;
        _showMeaning = false;
        _heard = null;
        _grade = null;
      });
      _prepare();
    } finally {
      _busy = false;
    }
  }

  /// Bấm "Đọc thử": nếu có Gemini key thì ghi âm và để AI nghe chấm điểm
  /// (chuẩn hơn nhận giọng của điện thoại). Không có key thì dùng cách cũ.
  Future<void> _onPronounce() async {
    if (_grading || _listening) return;
    if (_recording) return _stopAndGrade();
    final key = await Settings.instance.geminiKey();
    if (key == null || key.isEmpty) return _tryPronounce();
    await MediaService.instance.stop();
    final ok = await VoiceRecorder.instance.start();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không bật được micro. Kiểm tra quyền micro của app.'),
        ),
      );
      return;
    }
    setState(() {
      _recording = true;
      _grade = null;
      _heard = null;
    });
    _autoStop = Timer(const Duration(seconds: 4), _stopAndGrade);
  }

  Future<void> _stopAndGrade() async {
    _autoStop?.cancel();
    if (!_recording) return;
    final w = _w;
    setState(() {
      _recording = false;
      _grading = true;
    });
    final wav = await VoiceRecorder.instance.stop();
    if (wav == null) {
      if (mounted) {
        setState(() {
          _grading = false;
          _grade = {
            'heard': '',
            'correct': false,
            'score': 0,
            'tip': 'Không nghe thấy tiếng. Bấm lại rồi đọc to, rõ hơn nhé.',
          };
        });
      }
      return;
    }
    try {
      final g = await GeminiService.instance.checkPronunciation(
        word: w.word,
        wav: wav,
      );
      if (!mounted || w != _w) return;
      setState(() => _grade = g);
    } catch (e) {
      if (!mounted || w != _w) return;
      setState(
        () => _grade = {
          'heard': '',
          'correct': false,
          'score': 0,
          'tip': 'AI chưa chấm được ($e). Thử lại sau nhé.',
        },
      );
    } finally {
      if (mounted) setState(() => _grading = false);
    }
  }

  Future<void> _tryPronounce() async {
    await MediaService.instance.stop();
    setState(() {
      _listening = true;
      _heard = null;
    });
    final ok = await SpeechService.instance.listen(
      onText: (text, isFinal) {
        if (!mounted) return;
        setState(() {
          _heard = text;
          if (isFinal) _listening = false;
        });
      },
    );
    if (!ok && mounted) {
      setState(() => _listening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không bật được micro. Kiểm tra quyền micro của app.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(child: Text('Không có từ nào ở đây.')),
      );
    }
    final w = _w;
    final style = TopicStyle.of(w.topic);
    final heardOk =
        _heard != null &&
        _heard!.toLowerCase().contains(
          w.word.toLowerCase().replaceAll('-', ' '),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_i + 1}/${widget.words.length}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: style.color,
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: RoundProgress(
              value: (_i + 1) / widget.words.length,
              color: style.color,
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0.15, 0),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: _WordCard(
                      key: ValueKey(w.id),
                      word: w,
                      style: style,
                      onPlay: () => MediaService.instance.playWord(w),
                    ),
                  ),
                  const SizedBox(height: 16),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 250),
                    crossFadeState: _showMeaning
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('show-meaning'),
                        icon: const Icon(Icons.visibility_rounded),
                        label: const Text('Xem nghĩa'),
                        onPressed: () => setState(() => _showMeaning = true),
                      ),
                    ),
                    secondChild: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.meaningVi,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: style.color,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        w.exampleEn,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        w.exampleVi,
                                        style: const TextStyle(
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  color: style.color,
                                  icon: const Icon(Icons.volume_up_rounded),
                                  onPressed: () =>
                                      MediaService.instance.speak(w.exampleEn),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.orange,
                        side: const BorderSide(
                          color: AppColors.orange,
                          width: 1.5,
                        ),
                      ),
                      key: const Key('btn-pronounce'),
                      icon: Icon(
                        _recording
                            ? Icons.stop_circle_rounded
                            : (_listening || _grading)
                            ? Icons.graphic_eq_rounded
                            : Icons.mic_rounded,
                      ),
                      label: Text(
                        _recording
                            ? 'Đang ghi âm... bấm để dừng'
                            : _grading
                            ? 'AI đang chấm...'
                            : _listening
                            ? 'Đang nghe...'
                            : 'Đọc thử',
                      ),
                      onPressed: (_listening || _grading) ? null : _onPronounce,
                    ),
                  ),
                  if (_grade != null) ...[
                    const SizedBox(height: 12),
                    ResultBanner(
                      key: const Key('pronounce-result'),
                      ok: _grade!['correct'] == true,
                      text: [
                        if ((_grade!['heard'] ?? '').toString().isNotEmpty)
                          'AI nghe thành: "${_grade!['heard']}"',
                        'Điểm: ${_grade!['score'] ?? 0}/10',
                        if ((_grade!['tip'] ?? '').toString().isNotEmpty)
                          '${_grade!['tip']}',
                      ].join('\n'),
                    ),
                  ],
                  if (_heard != null && _heard!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ResultBanner(
                      ok: heardOk,
                      text: heardOk
                          ? 'Chuẩn! App nghe được: "$_heard"'
                          : 'App nghe thành: "$_heard". Nghe lại và thử lần nữa.',
                    ),
                  ],
                ],
              ),
            ),
            if (_reviewMode)
              _GradeButtons(word: w, onGrade: _grade4)
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('btn-forgot'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.red.withValues(
                            alpha: 0.12,
                          ),
                          foregroundColor: AppColors.red,
                        ),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _answer(false),
                        label: const Text('Chưa nhớ'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('btn-remember'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.green,
                        ),
                        icon: const Icon(Icons.check_rounded),
                        onPressed: () => _answer(true),
                        label: const Text('Nhớ rồi'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WordCard extends StatelessWidget {
  final Word word;
  final TopicStyle style;
  final VoidCallback onPlay;
  const _WordCard({
    super.key,
    required this.word,
    required this.style,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final w = word;
    final emoji = Text(w.emoji, style: const TextStyle(fontSize: 72));
    return GradientCard(
      gradient: style.gradient,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        children: [
          Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: (w.imageUrl != null && w.imageUrl!.isNotEmpty)
                ? Image.network(
                    w.imageUrl!,
                    width: 150,
                    height: 150,
                    fit: BoxFit.cover,
                    frameBuilder: (context, child, frame, sync) =>
                        AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: const Duration(milliseconds: 250),
                          child: frame == null ? emoji : child,
                        ),
                    errorBuilder: (context, error, stack) => emoji,
                  )
                : emoji,
          ),
          const SizedBox(height: 16),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              w.word,
              style: const TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if ((w.ipa ?? '').isNotEmpty)
                Text(
                  w.ipa!,
                  style: const TextStyle(fontSize: 18, color: Colors.white),
                ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  w.pos,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          IconButton.filled(
            key: const Key('play-word'),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: style.color,
            ),
            iconSize: 32,
            icon: const Icon(Icons.volume_up_rounded),
            onPressed: onPlay,
          ),
        ],
      ),
    );
  }
}

/// Đổi số ngày ôn thành chữ ngắn: 10 phút, 3 ngày, 2 tháng.
String intervalLabel(int days) {
  if (days <= 0) return '10 phút';
  if (days < 30) return '$days ngày';
  if (days < 365) return '${(days / 30).round()} tháng';
  return '${(days / 365).toStringAsFixed(1)} năm';
}

/// 4 nút ôn tập ngắt quãng. Dưới mỗi nút là lần ôn sau.
class _GradeButtons extends StatelessWidget {
  final Word word;
  final void Function(int grade) onGrade;
  const _GradeButtons({required this.word, required this.onGrade});

  static const _grades = [
    (AppDb.again, 'Quên', AppColors.red, 'btn-forgot'),
    (AppDb.hard, 'Khó', AppColors.orange, 'btn-hard'),
    (AppDb.good, 'Nhớ', AppColors.green, 'btn-remember'),
    (AppDb.easy, 'Dễ', AppColors.blue, 'btn-easy'),
  ];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Bạn nhớ từ này thế nào?',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (g, label, color, key) in _grades)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FilledButton(
                    key: Key(key),
                    style: FilledButton.styleFrom(
                      backgroundColor: color.withValues(
                        alpha: g == AppDb.good ? 1 : 0.14,
                      ),
                      foregroundColor: g == AppDb.good ? Colors.white : color,
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 2,
                      ),
                    ),
                    onPressed: () => onGrade(g),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          intervalLabel(
                            AppDb.nextInterval(word.intervalDays, g),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
