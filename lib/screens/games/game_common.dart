import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../services/db.dart';
import '../../services/level.dart';
import '../../services/settings.dart';
import '../../theme.dart';

/// Kho từ cho game: ưu tiên từ đã học (ôn lại), chưa đủ thì lấy cả kho.
Future<List<Word>> gameWords({int min = 8, Random? random}) async {
  final learned = await AppDb.instance.learnedWords();
  final pool = learned.length >= min ? learned : await AppDb.instance.allWords();
  return pool..shuffle(random ?? Random());
}

/// Người mới (A1-A2) chơi dễ hơn: nhiều thời gian, gợi ý nhiều hơn.
bool get easyMode {
  final c = Level.current.cefr;
  return c == 'A1' || c == 'A2';
}

/// Hộp thoại cuối game: điểm, kỷ lục, chơi lại hoặc thoát.
Future<void> showGameOver(
  BuildContext context, {
  required String game,
  required int score,
  required String detail,
  required VoidCallback onReplay,
}) async {
  final best = Settings.instance.bestScore(game);
  final isRecord = await Settings.instance.saveScore(game, score);
  if (!context.mounted) return;
  final again = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: Text(isRecord ? '🏆' : (score > 0 ? '🎉' : '💪'), style: const TextStyle(fontSize: 56)),
      title: Text(isRecord ? 'Kỷ lục mới!' : 'Hết giờ!', textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$score điểm',
              key: const Key('game-score'),
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.violet)),
          const SizedBox(height: 4),
          Text(detail, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('Kỷ lục: ${max(best, score)}', style: const TextStyle(color: Colors.black54)),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Thoát')),
        FilledButton(
            key: const Key('game-replay'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Chơi lại')),
      ],
    ),
  );
  if (!context.mounted) return;
  if (again == true) {
    onReplay();
  } else {
    Navigator.of(context).pop();
  }
}

/// Thanh trên cùng của game: điểm, combo / lượt, thời gian.
class GameHud extends StatelessWidget {
  final Color color;
  final String left, right;
  final double? progress;
  const GameHud({super.key, required this.color, required this.left, required this.right, this.progress});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Row(
            children: [
              Text(left,
                  key: const Key('hud-left'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
              const Spacer(),
              Text(right,
                  key: const Key('hud-right'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            RoundProgress(value: progress!.clamp(0, 1), color: color),
          ],
        ],
      );
}

/// Ô chữ / ô từ bấm được (dùng cho ghép chữ và xếp câu).
class Tile extends StatelessWidget {
  final String text;
  final Color color;
  final bool used;
  final VoidCallback? onTap;
  final double fontSize;
  const Tile({
    super.key,
    required this.text,
    required this.color,
    this.used = false,
    this.onTap,
    this.fontSize = 20,
  });

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: used ? 0.25 : 1,
        child: Material(
          color: Colors.white,
          elevation: used ? 0 : 2,
          shadowColor: color.withValues(alpha: 0.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: color, width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: used ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(text,
                  style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: color)),
            ),
          ),
        ),
      );
}
