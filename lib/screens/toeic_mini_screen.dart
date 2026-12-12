import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/level.dart';
import '../services/media_service.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'passage_screen.dart' show ErrorRetry;

/// Luyện đề TOEIC mini: mỗi ngày 10 câu đủ Part 1 đến Part 7, do AI soạn
/// theo trình độ. Đề của ngày được lưu lại, làm lại trong ngày không tốn lượt AI.
class ToeicMiniScreen extends StatefulWidget {
  const ToeicMiniScreen({super.key});
  @override
  State<ToeicMiniScreen> createState() => _ToeicMiniScreenState();
}

class _ToeicMiniScreenState extends State<ToeicMiniScreen> {
  List<ToeicItem> _items = [];
  bool _loading = true;
  String? _error;
  int _i = 0;
  final _answers = <int?>[];
  int _playId = 0;
  bool _playing = false;
  bool _finished = false;

  static const _letters = ['A', 'B', 'C', 'D'];
  static const _color = Color(0xFF0EA5E9);

  ToeicItem get _q => _items[_i];
  int? get _picked => _answers[_i];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _playId++;
    MediaService.instance.stop();
    super.dispose();
  }

  String get _today => AppDb.dayKey(DateTime.now());

  Future<void> _load({bool fresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      List<ToeicItem>? items;
      final cached = fresh ? null : Settings.instance.toeicSet(_today);
      if (cached != null) {
        items = ToeicItem.listFromJson(jsonDecode(cached) as List);
      }
      if (items == null || items.isEmpty) {
        final learned = (await AppDb.instance.learnedWords()).map((w) => w.word).toList()..shuffle();
        items = await GeminiService.instance.makeToeicSet(level: Level.current, learnedWords: learned);
        await Settings.instance.setToeicSet(_today, jsonEncode([for (final it in items) it.toJson()]));
      }
      if (!mounted) return;
      setState(() {
        _items = items!;
        _answers
          ..clear()
          ..addAll(List.filled(items.length, null));
        _i = 0;
        _finished = false;
        _loading = false;
      });
      _autoPlay();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  void _autoPlay() {
    if (_items.isNotEmpty && _q.isListening && _picked == null) _play();
  }

  static String _spoken(String s) => s.replaceAll(RegExp(r'^(Man|Woman|M|W)\s*:\s*', multiLine: true), '');

  /// Đọc phần nghe: Part 1 đọc 4 câu mô tả, Part 2 đọc câu hỏi rồi 3 câu đáp.
  Future<void> _play() async {
    final id = ++_playId;
    final q = _q;
    setState(() => _playing = true);
    await MediaService.instance.stop();
    final m = MediaService.instance;
    if (q.audio.isNotEmpty) {
      await m.speakAndWait(_spoken(q.audio), rate: 0.45);
    }
    if (q.optionsHidden) {
      for (final (k, o) in q.options.indexed) {
        if (id != _playId || !mounted) return;
        await m.speakAndWait('${_letters[k]}. $o', rate: 0.45);
      }
    }
    if (id == _playId && mounted) setState(() => _playing = false);
  }

  Future<void> _pick(int k) async {
    if (_picked != null) return;
    _playId++;
    MediaService.instance.stop();
    setState(() {
      _answers[_i] = k;
      _playing = false;
    });
  }

  void _next() {
    if (_i + 1 >= _items.length) {
      _finish();
      return;
    }
    setState(() => _i++);
    _autoPlay();
  }

  String _mistakeText(ToeicItem q) => switch (q.part) {
        1 => 'Part 1 · ${q.scene}',
        2 => 'Part 2 · ${q.audio}',
        6 => 'Part 6 · ${q.passage}',
        _ => 'Part ${q.part} · ${q.question}',
      };

  Future<void> _finish() async {
    final db = AppDb.instance;
    final score = [for (var k = 0; k < _items.length; k++) _answers[k] == _items[k].answer].where((x) => x).length;
    final id = await db.startAttempt('toeic', _items.length);
    for (var k = 0; k < _items.length; k++) {
      final q = _items[k];
      final ok = _answers[k] == q.answer;
      final picked = _answers[k] == null ? '' : q.options[_answers[k]!];
      await db.saveTestItem(id, 0, 'toeic-p${q.part}', q.question, picked, ok, q.explainVi);
      if (!ok) {
        await db.addSentenceMistake(_mistakeText(q), q.options[q.answer], 'toeic', note: q.explainVi);
      }
    }
    await db.finishAttempt(id, score);
    if (!mounted) return;
    setState(() => _finished = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TOEIC mini'),
        actions: [
          if (!_loading && _items.isNotEmpty && !_finished)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('${_i + 1}/${_items.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
        ],
        bottom: _loading || _items.isEmpty || _finished
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: RoundProgress(value: (_i + 1) / _items.length, color: _color),
                ),
              ),
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('AI đang soạn đề 10 câu từ Part 1 đến Part 7...'),
                ],
              ),
            )
          : _error != null
              ? ErrorRetry(message: _error!, onRetry: _load)
              : _finished
                  ? _summary()
                  : _question(),
    );
  }

  Widget _question() {
    final q = _q;
    final answered = _picked != null;
    return ListView(
      key: const Key('toeic-list'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: _color, borderRadius: BorderRadius.circular(12)),
              child: Text('Part ${q.part}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${q.partName} · ${q.isListening ? 'Nghe' : 'Đọc'}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (q.part == 1 && q.scene.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(q.scene.replaceFirst(' - ', '\n'),
                key: const Key('toeic-scene'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, height: 1.5)),
          ),
        if (q.isListening) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('toeic-play'),
            icon: Icon(_playing ? Icons.graphic_eq_rounded : Icons.volume_up_rounded),
            label: Text(_playing ? 'Đang đọc...' : 'Nghe lại'),
            onPressed: _play,
          ),
        ],
        if (q.passage.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(q.passage, key: const Key('toeic-passage'), style: const TextStyle(fontSize: 16, height: 1.4)),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(q.question, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        for (final (k, o) in q.options.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              key: Key('toeic-opt-$k'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                backgroundColor: !answered
                    ? null
                    : k == q.answer
                        ? AppColors.green.withValues(alpha: 0.15)
                        : k == _picked
                            ? AppColors.red.withValues(alpha: 0.15)
                            : null,
              ),
              onPressed: () => _pick(k),
              child: Text(
                q.optionsHidden && !answered ? '(${_letters[k]})' : '(${_letters[k]}) $o',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        if (answered) ...[
          const SizedBox(height: 6),
          ResultBanner(
            key: const Key('toeic-result'),
            ok: _picked == q.answer,
            text: '${_picked == q.answer ? 'Đúng rồi!' : 'Đáp án đúng: (${_letters[q.answer]})'}\n${q.explainVi}',
          ),
          if (q.audio.isNotEmpty) ...[
            const SizedBox(height: 8),
            ExpansionTile(
              title: const Text('Xem lời bài nghe'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(q.audio),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('toeic-next'),
            onPressed: _next,
            child: Text(_i + 1 >= _items.length ? 'Xem kết quả' : 'Câu tiếp'),
          ),
        ],
      ],
    );
  }

  Widget _summary() {
    final byPart = <int, (int, int)>{};
    for (var k = 0; k < _items.length; k++) {
      final p = _items[k].part;
      final (ok, n) = byPart[p] ?? (0, 0);
      byPart[p] = (ok + (_answers[k] == _items[k].answer ? 1 : 0), n + 1);
    }
    final score = byPart.values.fold(0, (a, v) => a + v.$1);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        GradientCard(
          gradient: const LinearGradient(colors: [_color, AppColors.violet]),
          child: Column(
            children: [
              Text(score == _items.length ? '💯' : score >= _items.length * 0.7 ? '🎉' : '💪',
                  style: const TextStyle(fontSize: 48)),
              Text('$score / ${_items.length} câu đúng',
                  key: const Key('toeic-score'),
                  style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
              const Text('Câu sai đã được lưu vào Sổ lỗi sai', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final e in (byPart.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
          ListTile(
            leading: CircleAvatar(
              backgroundColor: e.value.$1 == e.value.$2 ? AppColors.green : AppColors.orange,
              foregroundColor: Colors.white,
              child: Text('${e.key}'),
            ),
            title: Text('Part ${e.key}: ${ToeicItem.partNames[e.key]}'),
            trailing: Text('${e.value.$1}/${e.value.$2}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('toeic-new'),
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => _load(fresh: true),
          label: const Text('Làm đề khác'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Xong')),
      ],
    );
  }
}
