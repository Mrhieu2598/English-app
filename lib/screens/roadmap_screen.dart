import 'package:material_ui/material_ui.dart';

import '../services/level.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'level_screen.dart';

/// Lộ trình học: các chặng từ điểm bắt đầu tới mục tiêu và kế hoạch mỗi ngày.
class RoadmapScreen extends StatefulWidget {
  const RoadmapScreen({super.key});
  @override
  State<RoadmapScreen> createState() => _RoadmapScreenState();
}

class _RoadmapScreenState extends State<RoadmapScreen> {
  static const _partColors = {
    'Từ vựng': AppColors.blue,
    'Nghe': AppColors.teal,
    'Đọc': AppColors.green,
    'Viết': AppColors.orange,
    'Nói với AI': AppColors.pink,
  };

  Future<void> _nextStage(Level level) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xong chặng này?'),
        content: const Text(
          'Bài nghe, đọc, viết và AI sẽ khó hơn theo chặng mới. Nên lên chặng khi làm bài đoạn văn đúng từ 80% trở lên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Chưa'),
          ),
          FilledButton(
            key: const Key('stage-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lên chặng'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Settings.instance.setStageIndex(Settings.instance.stageIndex + 1);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final level = Level.current;
    final stages = level.stages;
    final cur = Settings.instance.stageIndex.clamp(0, stages.length);
    final finished = cur >= stages.length;
    final weeksLeft = stages.skip(cur).fold(0, (a, s) => a + s.weeks);
    final end = DateTime.now().add(Duration(days: weeksLeft * 7));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lộ trình của bạn'),
        actions: [
          TextButton.icon(
            key: const Key('roadmap-change'),
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const LevelScreen()),
            ),
            icon: const Icon(Icons.tune_rounded),
            label: const Text('Đổi'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          GradientCard(
            gradient: AppColors.heroGradient,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOEIC ${level.start} → ${level.target}',
                  key: const Key('roadmap-title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${Level.cefrOf(level.start)} → ${Level.cefrOf(level.target)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 12),
                RoundProgress(
                  value: stages.isEmpty ? 1 : cur / stages.length,
                  color: Colors.white,
                ),
                const SizedBox(height: 8),
                Text(
                  finished
                      ? 'Đã xong lộ trình! Đi thi thử thôi 🎉'
                      : 'Chặng ${cur + 1}/${stages.length} · còn khoảng $weeksLeft tuần '
                            '(dự kiến ${end.month}/${end.year})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Mỗi buổi 1 tiếng',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                for (final (name, min) in level.dailyPlan)
                  Expanded(
                    flex: min,
                    child: Container(
                      height: 14,
                      color: _partColors[name] ?? AppColors.violet,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final (name, min) in level.dailyPlan)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _partColors[name] ?? AppColors.violet,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text('$name $min\''),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Mỗi ngày ${Settings.instance.newWordsPerDay} từ mới · '
            'bài đoạn văn ${level.passageWords.$1}-${level.passageWords.$2} từ · '
            'viết ${level.essayWords.$1}-${level.essayWords.$2} từ',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 20),
          const Text(
            'Các chặng',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (final (i, s) in stages.indexed)
            _StageTile(
              key: Key('stage-$i'),
              index: i,
              stage: s,
              done: i < cur,
              current: i == cur,
              last: i == stages.length - 1,
            ),
          if (!finished) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('stage-done'),
              onPressed: () => _nextStage(level),
              icon: const Icon(Icons.flag_rounded),
              label: const Text('Xong chặng này, lên chặng tiếp'),
            ),
          ],
        ],
      ),
    );
  }
}

class _StageTile extends StatelessWidget {
  final int index;
  final Stage stage;
  final bool done, current, last;
  const _StageTile({
    super.key,
    required this.index,
    required this.stage,
    required this.done,
    required this.current,
    required this.last,
  });

  @override
  Widget build(BuildContext context) {
    final c = done
        ? AppColors.green
        : (current ? AppColors.violet : Colors.black26);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 20,
                        )
                      : Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 3, color: c.withValues(alpha: 0.4)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: current
                    ? AppColors.violet.withValues(alpha: 0.1)
                    : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: current
                    ? Border.all(color: AppColors.violet, width: 1.5)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${stage.name} · ${stage.cefr}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text('~${stage.weeks} tuần', style: TextStyle(color: c)),
                    ],
                  ),
                  Text(
                    'TOEIC ${stage.from} → ${stage.to}',
                    style: TextStyle(color: c, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(stage.focus),
                  if (current)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '👉 Bạn đang ở đây',
                        style: TextStyle(
                          color: AppColors.violet,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
