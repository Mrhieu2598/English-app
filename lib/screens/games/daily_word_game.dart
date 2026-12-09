import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../services/daily.dart';
import '../../services/db.dart';
import '../../services/media_service.dart';
import '../../services/settings.dart';
import '../../theme.dart';
import 'game_common.dart';

enum LetterState { none, absent, present, correct }

/// Chấm một lượt đoán kiểu Wordle (xử lý đúng chữ lặp lại).
List<LetterState> scoreGuess(String guess, String answer) {
  final res = List.filled(guess.length, LetterState.absent);
  final left = <String, int>{};
  for (var i = 0; i < answer.length; i++) {
    if (guess[i] == answer[i]) {
      res[i] = LetterState.correct;
    } else {
      left[answer[i]] = (left[answer[i]] ?? 0) + 1;
    }
  }
  for (var i = 0; i < guess.length; i++) {
    if (res[i] == LetterState.correct) continue;
    final n = left[guess[i]] ?? 0;
    if (n > 0) {
      res[i] = LetterState.present;
      left[guess[i]] = n - 1;
    }
  }
  return res;
}

/// Từ bí ẩn mỗi ngày: đoán từ tiếng Anh trong 6 lượt. Mỗi ngày một từ mới.
class DailyWordGame extends StatefulWidget {
  final DateTime? today; // để test
  const DailyWordGame({super.key, this.today});
  static const id = 'daily-word';
  static const maxGuesses = 6;

  @override
  State<DailyWordGame> createState() => _DailyWordGameState();
}

class _DailyWordGameState extends State<DailyWordGame> {
  static const _color = AppColors.orange;
  late final DateTime _day = widget.today ?? DateTime.now();
  late final String _key = Daily.dayKey(_day);
  Word? _w;
  List<String> _guesses = [];
  String _typing = '';
  String? _msg; // nhắc nhỏ phía trên bàn phím (không dùng SnackBar vì che bàn phím)

  String get _answer => _w!.word;
  bool get _won => _guesses.contains(_answer);
  bool get _done => _won || _guesses.length >= DailyWordGame.maxGuesses;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await AppDb.instance.allWords();
    if (!mounted) return;
    setState(() {
      _w = Daily.puzzleWord(all, _day, maxLen: easyMode ? 6 : 8);
      _guesses = List.of(Settings.instance.dailyGuesses(_key));
    });
  }

  void _type(String c) {
    if (_done || _typing.length >= _answer.length) return;
    setState(() {
      _typing += c;
      _msg = null;
    });
  }

  void _back() {
    if (_done || _typing.isEmpty) return;
    setState(() => _typing = _typing.substring(0, _typing.length - 1));
  }

  Future<void> _enter() async {
    if (_done) return;
    if (_typing.length < _answer.length) {
      setState(() => _msg = 'Từ này có ${_answer.length} chữ cái.');
      return;
    }
    setState(() {
      _guesses.add(_typing);
      _typing = '';
    });
    await Settings.instance.setDailyGuesses(_key, _guesses);
    if (_done) {
      MediaService.instance.speak(_answer);
      if (_won) {
        await Settings.instance.saveScore(
            DailyWordGame.id, (DailyWordGame.maxGuesses + 1 - _guesses.length) * 10);
      }
    }
  }

  Map<String, LetterState> get _keyStates {
    final m = <String, LetterState>{};
    for (final g in _guesses) {
      final s = scoreGuess(g, _answer);
      for (var i = 0; i < g.length; i++) {
        final old = m[g[i]] ?? LetterState.none;
        if (s[i].index > old.index) m[g[i]] = s[i];
      }
    }
    return m;
  }

  static Color colorOf(LetterState s) => switch (s) {
        LetterState.correct => AppColors.green,
        LetterState.present => AppColors.yellow,
        LetterState.absent => Colors.black38,
        LetterState.none => Colors.white,
      };

  @override
  Widget build(BuildContext context) {
    final w = _w;
    return Scaffold(
      appBar: AppBar(title: const Text('🔤 Từ bí ẩn hôm nay')),
      body: w == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    children: [
                      Text(
                        'Gợi ý: chủ đề ${w.topic} · ${w.word.length} chữ cái'
                        '${_guesses.length >= 3 || _done ? ' · ${w.emoji} ${w.meaningVi}' : ''}',
                        key: const Key('dw-hint'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      if (_guesses.length < 3 && !_done)
                        const Text('Đoán sai 3 lần sẽ hiện nghĩa tiếng Việt.',
                            textAlign: TextAlign.center, style: TextStyle(color: Colors.black45)),
                      const SizedBox(height: 14),
                      for (var r = 0; r < DailyWordGame.maxGuesses; r++) _row(r),
                      if (_done) ...[
                        const SizedBox(height: 10),
                        ResultBanner(
                          key: const Key('dw-result'),
                          ok: _won,
                          text: _won
                              ? 'Đoán đúng "${w.word}" sau ${_guesses.length} lượt! Ngày mai có từ mới.'
                              : 'Từ hôm nay là "${w.word}" (${w.meaningVi}). Ngày mai thử lại nhé!',
                        ),
                        const SizedBox(height: 8),
                        Text('💬 ${w.exampleEn}', textAlign: TextAlign.center),
                      ],
                    ],
                  ),
                ),
                if (_msg != null && !_done)
                  Text(_msg!,
                      key: const Key('dw-msg'),
                      style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700)),
                if (!_done) _keyboard(),
              ],
            ),
    );
  }

  Widget _row(int r) {
    final len = _answer.length;
    final String text;
    List<LetterState>? states;
    if (r < _guesses.length) {
      text = _guesses[r];
      states = scoreGuess(text, _answer);
    } else if (r == _guesses.length) {
      text = _typing;
    } else {
      text = '';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < len; i++)
            Flexible(
              child: Container(
                key: Key('dw-cell-$r-$i'),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                constraints: const BoxConstraints(maxWidth: 48),
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: states == null ? Colors.white : colorOf(states[i]),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: states == null
                          ? (i < text.length ? _color : Colors.black12)
                          : Colors.transparent,
                      width: 2),
                ),
                child: Text(
                  i < text.length ? text[i].toUpperCase() : '',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: states == null ? Colors.black87 : Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _keyboard() {
    const rows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
    final ks = _keyStates;
    Widget key(String label, VoidCallback onTap, {int flex = 2, Key? k, Color? bg, IconData? icon}) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.all(2.5),
            child: Material(
              color: bg ?? const Color(0xFFE8E6F5),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                key: k,
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: SizedBox(
                  height: 50,
                  child: Center(
                    child: icon != null
                        ? Icon(icon, color: bg == null ? Colors.black87 : Colors.white)
                        : Text(label,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: bg == null ? Colors.black87 : Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(
          children: [
            for (final (i, row) in rows.indexed)
              Row(
                children: [
                  if (i == 1) const Spacer(),
                  if (i == 2) key('', _enter, flex: 3, k: const Key('dw-enter'), bg: _color, icon: Icons.keyboard_return_rounded),
                  for (final c in row.split(''))
                    key(c.toUpperCase(), () => _type(c),
                        k: Key('dw-key-$c'),
                        bg: switch (ks[c]) {
                          null || LetterState.none => null,
                          final s => colorOf(s),
                        }),
                  if (i == 2) key('', _back, flex: 3, k: const Key('dw-back'), icon: Icons.backspace_outlined),
                  if (i == 1) const Spacer(),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
