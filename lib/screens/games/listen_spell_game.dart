import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../services/db.dart';
import '../../services/media_service.dart';
import '../../theme.dart';
import 'game_common.dart';

/// Nghe và ghép chữ: app đọc một từ, bấm các chữ cái theo đúng thứ tự.
class ListenSpellGame extends StatefulWidget {
  final Random? random;
  const ListenSpellGame({super.key, this.random});
  static const id = 'listen-spell';
  static const rounds = 10;

  @override
  State<ListenSpellGame> createState() => _ListenSpellGameState();
}

class _ListenSpellGameState extends State<ListenSpellGame> {
  static const _color = AppColors.blue;
  late final Random _rnd = widget.random ?? Random();
  List<Word> _words = [];
  int _round = 0;
  int _score = 0;
  int _correct = 0;
  List<String> _tiles = [];
  final List<int> _chosen = []; // vị trí ô chữ đã bấm
  bool _hint = false;
  bool? _ok;

  Word get _w => _words[_round];
  String get _answer => _w.word.toLowerCase();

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

  Future<void> _start() async {
    final maxLen = easyMode ? 7 : 10;
    final words = (await gameWords(random: _rnd))
        .where((w) => RegExp(r'^[a-z]+$').hasMatch(w.word.toLowerCase()) && w.word.length <= maxLen)
        .take(ListenSpellGame.rounds)
        .toList();
    if (!mounted) return;
    setState(() {
      _words = words;
      _round = 0;
      _score = 0;
      _correct = 0;
    });
    _setup();
  }

  void _setup() {
    const abc = 'abcdefghijklmnopqrstuvwxyz';
    final decoys = List.generate(easyMode ? 2 : 4, (_) => abc[_rnd.nextInt(26)]);
    setState(() {
      _tiles = [..._answer.split(''), ...decoys]..shuffle(_rnd);
      _chosen.clear();
      _hint = easyMode; // người mới: luôn thấy nghĩa
      _ok = null;
    });
    _say();
  }

  void _say() => MediaService.instance.speak(_w.word);

  Future<void> _tap(int i) async {
    if (_ok != null || _chosen.length >= _answer.length) return;
    setState(() => _chosen.add(i));
    if (_chosen.length < _answer.length) return;
    final typed = _chosen.map((k) => _tiles[k]).join();
    final ok = typed == _answer;
    setState(() {
      _ok = ok;
      if (ok) {
        _correct++;
        _score += 10 + (_hint && !easyMode ? 0 : 5);
      }
    });
    if (!ok) {
      _say();
      AppDb.instance.addWordMistake(_w, 'game');
    }
    await Future<void>.delayed(Duration(milliseconds: ok ? 700 : 1600));
    if (!mounted) return;
    if (_round + 1 >= _words.length) {
      showGameOver(context,
          game: ListenSpellGame.id,
          score: _score,
          detail: 'Ghép đúng $_correct/${_words.length} từ.',
          onReplay: _start);
      return;
    }
    setState(() => _round++);
    _setup();
  }

  void _undo() {
    if (_ok != null || _chosen.isEmpty) return;
    setState(() => _chosen.removeLast());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🎧 Nghe và ghép chữ')),
      body: _words.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                GameHud(
                  color: _color,
                  left: '$_score điểm',
                  right: 'Từ ${_round + 1}/${_words.length}',
                  progress: (_round + 1) / _words.length,
                ),
                const SizedBox(height: 24),
                Center(
                  child: Material(
                    color: _color,
                    shape: const CircleBorder(),
                    elevation: 4,
                    child: IconButton(
                      key: const Key('ls-play'),
                      iconSize: 56,
                      padding: const EdgeInsets.all(18),
                      color: Colors.white,
                      icon: const Icon(Icons.volume_up_rounded),
                      onPressed: _say,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: _hint
                      ? Text('${_w.emoji}  ${_w.meaningVi}',
                          key: const Key('ls-hint'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))
                      : TextButton.icon(
                          onPressed: () => setState(() => _hint = true),
                          icon: const Icon(Icons.lightbulb_outline_rounded),
                          label: const Text('Gợi ý nghĩa (không được +5)'),
                        ),
                ),
                const SizedBox(height: 20),
                // Các ô trả lời
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var k = 0; k < _answer.length; k++)
                      Container(
                        width: 38,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _ok == null
                              ? Colors.white
                              : (_ok! ? AppColors.green : AppColors.red).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border(
                              bottom: BorderSide(
                                  color: _ok == null ? _color : (_ok! ? AppColors.green : AppColors.red),
                                  width: 3)),
                        ),
                        child: Text(
                          _ok == false
                              ? _answer[k]
                              : (k < _chosen.length ? _tiles[_chosen[k]] : ''),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                        ),
                      ),
                  ],
                ),
                if (_ok != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _ok! ? '✅ Chuẩn! ${_w.word} = ${_w.meaningVi}' : '❌ Đáp án: ${_w.word} (${_w.meaningVi})',
                      key: const Key('ls-result'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _ok! ? AppColors.green : AppColors.red),
                    ),
                  ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _tiles.length; i++)
                      Tile(
                        key: Key('ls-tile-$i'),
                        text: _tiles[i].toUpperCase(),
                        color: _color,
                        used: _chosen.contains(i),
                        onTap: () => _tap(i),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    key: const Key('ls-undo'),
                    onPressed: _chosen.isEmpty || _ok != null ? null : _undo,
                    icon: const Icon(Icons.backspace_outlined),
                    label: const Text('Xoá chữ cuối'),
                  ),
                ),
              ],
            ),
    );
  }
}
