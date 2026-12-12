import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/level.dart';
import '../services/media_service.dart';
import '../services/settings.dart';
import '../services/speech_service.dart';
import '../services/voice_recorder.dart';
import '../theme.dart';

/// So khớp từng từ: trả về (% từ nói đúng, các từ bị thiếu/sai).
(int, List<String>) wordAccuracy(String target, String heard) {
  List<String> words(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9' ]"), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final t = words(target);
  final h = words(heard).toList();
  if (t.isEmpty) return (0, const []);
  final missed = <String>[];
  for (final w in t) {
    final k = h.indexOf(w);
    if (k < 0) {
      missed.add(w);
    } else {
      h.removeAt(k);
    }
  }
  return (((t.length - missed.length) * 100 / t.length).round(), missed);
}

/// Chọn câu cho shadowing: câu ví dụ của từ đã học (đủ thì thôi), ngắn trước
/// với người mới.
Future<List<Word>> shadowingSentences({int count = 10}) async {
  final learned = await AppDb.instance.learnedWords();
  final pool = learned.length >= count ? learned : await AppDb.instance.allWords();
  pool.shuffle();
  final cefr = Level.current.cefr;
  final maxWords = cefr == 'A1' ? 8 : cefr == 'A2' ? 11 : 99;
  final short = pool.where((w) => w.exampleEn.split(' ').length <= maxWords).toList();
  return (short.length >= count ? short : pool).take(count).toList();
}

/// Shadowing: nghe câu mẫu, nói lại theo, AI chấm độ chính xác, trôi chảy,
/// ngữ điệu và tốc độ.
class ShadowingScreen extends StatefulWidget {
  final List<Word>? sentences; // để test truyền sẵn
  const ShadowingScreen({super.key, this.sentences});
  @override
  State<ShadowingScreen> createState() => _ShadowingScreenState();
}

class _ShadowingScreenState extends State<ShadowingScreen> {
  List<Word> _items = [];
  int _i = 0;
  bool _hideText = false;
  bool _recording = false, _grading = false, _listening = false;
  Map<String, dynamic>? _grade;
  Timer? _autoStop;
  final _scores = <int>[];

  Word get _w => _items[_i];
  String get _sentence => _w.exampleEn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _autoStop?.cancel();
    MediaService.instance.stop();
    SpeechService.instance.stop();
    if (_recording) VoiceRecorder.instance.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final items = widget.sentences ?? await shadowingSentences();
    if (!mounted) return;
    setState(() => _items = items);
    if (items.isNotEmpty) _play();
  }

  Future<void> _play({bool slow = false}) async {
    await MediaService.instance.stop();
    await MediaService.instance.speakAndWait(_sentence, rate: slow ? 0.3 : 0.45);
  }

  /// Thời gian ghi âm tối đa theo độ dài câu.
  Duration get _maxRecord =>
      Duration(milliseconds: (2000 + _sentence.split(' ').length * 700).clamp(4000, 14000));

  Future<void> _onSpeak() async {
    if (_grading || _listening) return;
    if (_recording) return _stopAndGrade();
    final key = await Settings.instance.geminiKey();
    await MediaService.instance.stop();
    if (key == null || key.isEmpty) return _speakWithPhone();
    final ok = await VoiceRecorder.instance.start();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không bật được micro. Kiểm tra quyền micro của app.')));
      return;
    }
    setState(() {
      _recording = true;
      _grade = null;
    });
    _autoStop = Timer(_maxRecord, _stopAndGrade);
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
          _grade = {'heard': '', 'accuracy': 0, 'tip': 'Không nghe thấy tiếng. Bấm lại rồi nói to, rõ hơn nhé.'};
        });
      }
      return;
    }
    try {
      final g = await GeminiService.instance.gradeShadowing(sentence: w.exampleEn, wav: wav);
      if (!mounted || w != _w) return;
      await _save(g);
      setState(() => _grade = g);
    } catch (e) {
      if (!mounted || w != _w) return;
      setState(() => _grade = {'heard': '', 'accuracy': 0, 'tip': 'AI chưa chấm được ($e). Thử lại sau nhé.'});
    } finally {
      if (mounted) setState(() => _grading = false);
    }
  }

  /// Không có Gemini key: dùng nhận giọng của điện thoại, chỉ chấm độ chính xác.
  Future<void> _speakWithPhone() async {
    final w = _w;
    setState(() {
      _listening = true;
      _grade = null;
    });
    final ok = await SpeechService.instance.listen(onText: (text, isFinal) async {
      if (!mounted || !isFinal || w != _w) return;
      final (acc, missed) = wordAccuracy(w.exampleEn, text);
      final g = {
        'heard': text,
        'accuracy': acc,
        'missed': missed,
        'tip': 'Nhập Gemini key trong Cài đặt để AI chấm cả ngữ điệu và tốc độ.',
      };
      await _save(g);
      if (mounted) {
        setState(() {
          _listening = false;
          _grade = g;
        });
      }
    });
    if (!ok && mounted) {
      setState(() => _listening = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không bật được micro. Kiểm tra quyền micro của app.')));
    }
  }

  Future<void> _save(Map<String, dynamic> g) async {
    final acc = (g['accuracy'] as num?)?.toInt() ?? 0;
    _scores.add(acc);
    await AppDb.instance.bumpStat('shadowing');
    final heard = '${g['heard'] ?? ''}'.trim();
    if (acc < 70 && heard.isNotEmpty) {
      await AppDb.instance.addSentenceMistake(heard, _sentence, 'shadowing', note: '${g['tip'] ?? ''}');
    }
  }

  Future<void> _next() async {
    if (_i + 1 >= _items.length) {
      final avg = _scores.isEmpty ? 0 : (_scores.reduce((a, b) => a + b) / _scores.length).round();
      await showResultDialog(context,
          emoji: avg >= 80 ? '🦜' : '💪',
          title: 'Xong buổi shadowing!',
          message: 'Bạn đã nói ${_scores.length} lần, chính xác trung bình $avg%.');
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() {
      _i++;
      _grade = null;
    });
    _play();
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shadowing')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final w = _w;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shadowing'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_i + 1}/${_items.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const Text('Nghe câu mẫu, rồi bấm "Nói theo" và nói lại y hệt: cùng tốc độ, chỗ nhấn và lên xuống giọng.',
              style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 12),
          GradientCard(
            gradient: const LinearGradient(colors: [AppColors.teal, AppColors.blue]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(w.emoji, textAlign: TextAlign.center, style: const TextStyle(fontSize: 40)),
                const SizedBox(height: 8),
                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 200),
                  crossFadeState: _hideText ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                  firstChild: Column(
                    children: [
                      Text(w.exampleEn,
                          key: const Key('shadow-sentence'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(w.exampleVi, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                    ],
                  ),
                  secondChild: const SizedBox(
                    width: double.infinity,
                    child: Text('🙈 Chữ đang ẩn: chỉ nghe rồi nói theo',
                        textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _pill(Icons.volume_up_rounded, 'Nghe', () => _play(), const Key('shadow-play')),
                    _pill(Icons.slow_motion_video_rounded, 'Nghe chậm', () => _play(slow: true), null),
                    _pill(_hideText ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                        _hideText ? 'Hiện chữ' : 'Ẩn chữ', () => setState(() => _hideText = !_hideText), null),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('shadow-speak'),
            style: FilledButton.styleFrom(
              backgroundColor: _recording ? AppColors.red : AppColors.orange,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            icon: Icon(_recording
                ? Icons.stop_circle_rounded
                : (_grading || _listening)
                    ? Icons.graphic_eq_rounded
                    : Icons.mic_rounded),
            label: Text(_recording
                ? 'Đang ghi... bấm để dừng'
                : _grading
                    ? 'AI đang chấm...'
                    : _listening
                        ? 'Đang nghe...'
                        : 'Nói theo',
                style: const TextStyle(fontSize: 17)),
            onPressed: (_grading || _listening) ? null : _onSpeak,
          ),
          if (_grade != null) ...[
            const SizedBox(height: 16),
            _ShadowResult(grade: _grade!, sentence: w.exampleEn),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _onSpeak,
                    child: const Text('Nói lại'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('shadow-next'),
                    onPressed: _next,
                    child: Text(_i + 1 >= _items.length ? 'Xong' : 'Câu tiếp'),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 8),
            TextButton(onPressed: _next, child: const Text('Bỏ qua câu này')),
          ],
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap, Key? key) => ActionChip(
        key: key,
        avatar: Icon(icon, size: 18, color: AppColors.blue),
        label: Text(label),
        backgroundColor: Colors.white,
        onPressed: onTap,
      );
}

class _ShadowResult extends StatelessWidget {
  final Map<String, dynamic> grade;
  final String sentence;
  const _ShadowResult({required this.grade, required this.sentence});

  static const _speedText = {'slow': 'Hơi chậm', 'ok': 'Vừa', 'fast': 'Hơi nhanh'};

  @override
  Widget build(BuildContext context) {
    final acc = (grade['accuracy'] as num?)?.toInt() ?? 0;
    final missed = {for (final m in (grade['missed'] as List? ?? const [])) '$m'.toLowerCase()};
    final color = acc >= 80
        ? AppColors.green
        : acc >= 50
            ? AppColors.orange
            : AppColors.red;
    return Card(
      key: const Key('shadow-result'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('$acc%', style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: color)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(acc >= 80 ? 'Rất giống câu mẫu!' : acc >= 50 ? 'Khá rồi, thử lại nhé' : 'Nghe lại rồi nói chậm, rõ từng từ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Câu mẫu, tô đỏ từ bị thiếu/sai.
            Wrap(
              spacing: 4,
              runSpacing: 2,
              children: [
                for (final word in sentence.split(' '))
                  Text(word,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: missed.contains(word.toLowerCase().replaceAll(RegExp(r"[^a-z0-9']"), ''))
                            ? AppColors.red
                            : AppColors.ink,
                        decoration: missed.contains(word.toLowerCase().replaceAll(RegExp(r"[^a-z0-9']"), ''))
                            ? TextDecoration.underline
                            : null,
                      )),
              ],
            ),
            if ('${grade['heard'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Nghe được: "${grade['heard']}"', style: const TextStyle(color: Colors.black54)),
            ],
            if (grade['fluency'] is num) ...[
              const SizedBox(height: 10),
              _bar('Trôi chảy', (grade['fluency'] as num).toInt()),
              _bar('Ngữ điệu', ((grade['intonation'] as num?) ?? 0).toInt()),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Tốc độ: ${_speedText[grade['speed']] ?? grade['speed'] ?? ''}'),
              ),
            ],
            if ('${grade['tip'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('💡 ${grade['tip']}'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bar(String name, int v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(width: 90, child: Text(name)),
            Expanded(child: RoundProgress(value: (v / 10).clamp(0, 1).toDouble(), color: AppColors.teal)),
            const SizedBox(width: 8),
            Text('$v/10', style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );
}
