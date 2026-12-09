import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../services/media_service.dart';
import '../../theme.dart';
import 'game_common.dart';

/// Xếp câu: bấm các từ theo đúng thứ tự để tạo câu ví dụ của từ vựng.
class SentenceGame extends StatefulWidget {
  final Random? random;
  const SentenceGame({super.key, this.random});
  static const id = 'sentence';
  static const rounds = 8;
  static List<String> tokens(String s) => s.trim().split(RegExp(r'\s+'));

  @override
  State<SentenceGame> createState() => _SentenceGameState();
}

class _SentenceGameState extends State<SentenceGame> {
  static const _color = AppColors.green;
  late final Random _rnd = widget.random ?? Random();
  List<Word> _words = [];
  int _round = 0;
  int _score = 0;
  int _correct = 0;
  List<String> _target = [];
  List<String> _tiles = [];
  final List<int> _chosen = [];
  bool? _ok;

  Word get _w => _words[_round];

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    MediaService.instance.stop();
    super.dispose();
  }

  List<String> tokens(String s) => SentenceGame.tokens(s);

  Future<void> _start() async {
    final all = await gameWords(random: _rnd);
    // Người mới: ưu tiên câu ngắn.
    final words = easyMode
        ? (all.where((w) => tokens(w.exampleEn).length <= 7).toList()..addAll(all))
        : all;
    final seen = <int>{};
    final picked = [
      for (final w in words)
        if (seen.add(w.id)) w
    ].take(SentenceGame.rounds).toList();
    if (!mounted) return;
    setState(() {
      _words = picked;
      _round = 0;
      _score = 0;
      _correct = 0;
    });
    _setup();
  }

  void _setup() {
    final t = tokens(_w.exampleEn);
    var shuffled = List.of(t);
    for (var k = 0; k < 5 && shuffled.join(' ') == t.join(' ') && t.length > 1; k++) {
      shuffled.shuffle(_rnd);
    }
    setState(() {
      _target = t;
      _tiles = shuffled;
      _chosen.clear();
      _ok = null;
    });
  }

  Future<void> _tap(int i) async {
    if (_ok != null || _chosen.contains(i)) return;
    setState(() => _chosen.add(i));
    if (_chosen.length < _tiles.length) return;
    final ok = _chosen.map((k) => _tiles[k]).join(' ') == _target.join(' ');
    setState(() {
      _ok = ok;
      if (ok) {
        _correct++;
        _score += 5 + 2 * _target.length;
      }
    });
    MediaService.instance.speak(_w.exampleEn);
    await Future<void>.delayed(Duration(milliseconds: ok ? 1200 : 2200));
    if (!mounted) return;
    if (_round + 1 >= _words.length) {
      showGameOver(context,
          game: SentenceGame.id,
          score: _score,
          detail: 'Xếp đúng $_correct/${_words.length} câu.',
          onReplay: _start);
      return;
    }
    setState(() => _round++);
    _setup();
  }

  void _remove(int pos) {
    if (_ok != null) return;
    setState(() => _chosen.removeAt(pos));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🧩 Xếp câu')),
      body: _words.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                GameHud(
                  color: _color,
                  left: '$_score điểm',
                  right: 'Câu ${_round + 1}/${_words.length}',
                  progress: (_round + 1) / _words.length,
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.yellow.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Xếp thành câu có nghĩa:', style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 4),
                      Text('🇻🇳 ${_w.exampleVi}',
                          key: const Key('sg-clue'),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('Từ khoá: ${_w.emoji} ${_w.word}', style: const TextStyle(color: Colors.black54)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Câu đang xếp
                Container(
                  constraints: const BoxConstraints(minHeight: 110),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _ok == null
                        ? Colors.white
                        : (_ok! ? AppColors.green : AppColors.red).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: _ok == null ? Colors.black12 : (_ok! ? AppColors.green : AppColors.red),
                        width: 1.5),
                  ),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (_chosen.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(8),
                          child: Text('Bấm các từ bên dưới theo thứ tự…',
                              style: TextStyle(color: Colors.black38)),
                        ),
                      for (var p = 0; p < _chosen.length; p++)
                        Tile(
                          key: Key('sg-ans-$p'),
                          text: _tiles[_chosen[p]],
                          color: AppColors.violet,
                          fontSize: 17,
                          onTap: () => _remove(p),
                        ),
                    ],
                  ),
                ),
                if (_ok != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _ok! ? '✅ Chính xác!' : '❌ Câu đúng: ${_w.exampleEn}',
                      key: const Key('sg-result'),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _ok! ? AppColors.green : AppColors.red),
                    ),
                  ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _tiles.length; i++)
                      Tile(
                        key: Key('sg-tile-$i'),
                        text: _tiles[i],
                        color: _color,
                        fontSize: 17,
                        used: _chosen.contains(i),
                        onTap: () => _tap(i),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Center(
                  child: Text('Bấm vào từ ở khung trên để bỏ ra.',
                      style: TextStyle(color: Colors.black45)),
                ),
              ],
            ),
    );
  }
}
