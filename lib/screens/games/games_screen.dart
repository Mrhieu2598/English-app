import 'package:material_ui/material_ui.dart';

import '../../services/daily.dart';
import '../../services/level.dart';
import '../../services/settings.dart';
import '../../theme.dart';
import 'daily_word_game.dart';
import 'listen_spell_game.dart';
import 'sentence_game.dart';
import 'speed_match_game.dart';

class _GameInfo {
  final String id, emoji, title, desc;
  final List<Color> colors;
  final Widget Function() build;
  const _GameInfo(this.id, this.emoji, this.title, this.desc, this.colors, this.build);
}

/// Danh sách trò chơi, kèm kỷ lục của từng trò.
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});
  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  static final _games = [
    _GameInfo(DailyWordGame.id, '🔤', 'Từ bí ẩn hôm nay', 'Đoán từ tiếng Anh trong 6 lượt. Mỗi ngày một từ.',
        const [AppColors.orange, AppColors.yellow], () => const DailyWordGame()),
    _GameInfo(SpeedMatchGame.id, '⚡', 'Ghép nghĩa nhanh', 'Chọn nghĩa đúng thật nhanh. Đúng liên tiếp được nhân điểm.',
        const [AppColors.pink, AppColors.violet], () => const SpeedMatchGame()),
    _GameInfo(ListenSpellGame.id, '🎧', 'Nghe và ghép chữ', 'Nghe từ rồi bấm chữ cái theo đúng thứ tự.',
        const [AppColors.blue, AppColors.teal], () => const ListenSpellGame()),
    _GameInfo(SentenceGame.id, '🧩', 'Xếp câu', 'Xếp các từ thành câu đúng theo nghĩa tiếng Việt.',
        const [AppColors.green, AppColors.teal], () => const SentenceGame()),
  ];

  Future<void> _open(_GameInfo g) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => g.build()));
    if (mounted) setState(() {});
  }

  String _status(_GameInfo g) {
    final s = Settings.instance;
    if (g.id == DailyWordGame.id) {
      final today = s.dailyGuesses(Daily.dayKey(DateTime.now()));
      if (today.isEmpty) return 'Chưa chơi hôm nay';
      return today.length >= DailyWordGame.maxGuesses ? 'Hôm nay đã chơi' : 'Đang đoán (${today.length}/6)';
    }
    final best = s.bestScore(g.id);
    return best == 0 ? 'Chưa có kỷ lục' : '🏆 Kỷ lục: $best';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🎮 Trò chơi')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            'Chơi bằng từ bạn đã học (chưa đủ thì lấy cả kho từ). '
            'Độ khó theo trình độ ${Level.current.cefr}.',
            style: const TextStyle(color: Colors.black54, fontSize: 15),
          ),
          const SizedBox(height: 14),
          for (final g in _games) ...[
            GradientCard(
              key: Key('game-${g.id}'),
              gradient: LinearGradient(colors: g.colors),
              onTap: () => _open(g),
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
              child: Row(
                children: [
                  Text(g.emoji, style: const TextStyle(fontSize: 42)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.title,
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(g.desc, style: const TextStyle(color: Colors.white, fontSize: 14)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(_status(g),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 36),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
