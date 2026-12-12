import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../services/db.dart';
import '../../services/media_service.dart';
import '../../theme.dart';
import 'game_common.dart';

/// Ghép nghĩa nhanh: chọn nghĩa đúng càng nhanh càng tốt trước khi hết giờ.
/// Đúng liên tiếp thì nhân điểm (combo), sai bị trừ 3 giây.
class SpeedMatchGame extends StatefulWidget {
  final Random? random;
  const SpeedMatchGame({super.key, this.random});
  static const id = 'speed-match';

  @override
  State<SpeedMatchGame> createState() => _SpeedMatchGameState();
}

class _SpeedMatchGameState extends State<SpeedMatchGame> {
  static const _color = AppColors.pink;
  late final Random _rnd = widget.random ?? Random();
  late final int _total = easyMode ? 75 : 60;
  List<Word> _words = [];
  int _i = 0;
  int _left = 0;
  int _score = 0;
  int _combo = 0;
  int _correct = 0;
  bool _reverse = false; // true: cho nghĩa tiếng Việt, chọn từ tiếng Anh
  List<Word> _options = [];
  int? _picked;
  Timer? _timer;
  bool _over = false;

  Word get _w => _words[_i % _words.length];

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    MediaService.instance.stop();
    super.dispose();
  }

  Future<void> _start() async {
    final words = await gameWords(random: _rnd);
    if (!mounted) return;
    setState(() {
      _words = words;
      _i = 0;
      _left = _total;
      _score = 0;
      _combo = 0;
      _correct = 0;
      _over = false;
    });
    _next(first: true);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _over) return;
      setState(() => _left--);
      if (_left <= 0) _end();
    });
  }

  void _next({bool first = false}) {
    if (!first) _i++;
    final w = _w;
    final others = _words.where((x) => x.id != w.id && x.meaningVi != w.meaningVi).toList()
      ..shuffle(_rnd);
    setState(() {
      _picked = null;
      _reverse = !easyMode && _rnd.nextInt(3) == 0;
      _options = [w, ...others.take(3)]..shuffle(_rnd);
    });
    if (!_reverse) MediaService.instance.speak(w.word);
  }

  Future<void> _pick(int k) async {
    if (_picked != null || _over) return;
    final ok = _options[k].id == _w.id;
    setState(() {
      _picked = k;
      if (ok) {
        _combo++;
        _correct++;
        _score += 10 * (1 + _combo ~/ 3);
      } else {
        AppDb.instance.addWordMistake(_w, 'game');
        _combo = 0;
        _left = max(0, _left - 3);
      }
    });
    await Future<void>.delayed(Duration(milliseconds: ok ? 250 : 700));
    if (!mounted || _over) return;
    if (_left <= 0) return _end();
    _next();
  }

  void _end() {
    if (_over) return;
    _over = true;
    _timer?.cancel();
    showGameOver(
      context,
      game: SpeedMatchGame.id,
      score: _score,
      detail: 'Đúng $_correct từ trong $_total giây.',
      onReplay: _start,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('⚡ Ghép nghĩa nhanh')),
      body: _words.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                children: [
                  GameHud(
                    color: _color,
                    left: '$_score điểm${_combo >= 3 ? '  🔥x${1 + _combo ~/ 3}' : ''}',
                    right: '⏱ $_left s',
                    progress: _left / _total,
                  ),
                  const Spacer(),
                  Text(_reverse ? '🇻🇳' : _w.emoji, style: const TextStyle(fontSize: 56)),
                  const SizedBox(height: 8),
                  Text(
                    _reverse ? _w.meaningVi : _w.word,
                    key: const Key('sm-question'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
                  ),
                  Text(_reverse ? 'Chọn từ tiếng Anh' : 'Chọn nghĩa đúng',
                      style: const TextStyle(color: Colors.black54)),
                  const Spacer(),
                  for (var k = 0; k < _options.length; k++) _option(k),
                ],
              ),
            ),
    );
  }

  Widget _option(int k) {
    final o = _options[k];
    Color bg = Colors.white;
    if (_picked != null) {
      if (o.id == _w.id) {
        bg = AppColors.green.withValues(alpha: 0.25);
      } else if (k == _picked) {
        bg = AppColors.red.withValues(alpha: 0.25);
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        width: double.infinity,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            key: Key('sm-opt-$k'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => _pick(k),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              child: Text(_reverse ? o.word : o.meaningVi,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}
