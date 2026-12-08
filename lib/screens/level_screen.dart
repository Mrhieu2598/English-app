import 'package:material_ui/material_ui.dart';

import '../services/level.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'roadmap_screen.dart';

/// Chọn trình độ TOEIC bắt đầu và mục tiêu. Lộ trình tạo theo hai mốc này.
class LevelScreen extends StatefulWidget {
  const LevelScreen({super.key});
  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  late int _start = Settings.instance.toeicStart;
  late int _target = Settings.instance.toeicTarget;

  Future<void> _save() async {
    final s = Settings.instance;
    await s.setLevel(_start, _target);
    await s.setNewWordsPerDay(Level(_start, _target).newWordsPerDay);
    if (!mounted) return;
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const RoadmapScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final valid = _target > _start;
    final preview = Level(_start, valid ? _target : _start + 100);
    return Scaffold(
      appBar: AppBar(title: const Text('Trình độ và mục tiêu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const Text(
            'Trình độ TOEIC hiện tại của bạn',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Text(
            'Chưa thi thì chọn mức bạn đoán gần đúng nhất.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 10),
          for (final (i, o) in Level.startOptions.indexed)
            _OptionTile(
              key: Key('start-$i'),
              option: o,
              selected: _start == o.score,
              color: AppColors.blue,
              onTap: () => setState(() {
                _start = o.score;
                if (_target <= _start) {
                  _target = Level.targetOptions
                      .firstWhere(
                        (t) => t.score > _start,
                        orElse: () => Level.targetOptions.last,
                      )
                      .score;
                }
              }),
            ),
          const SizedBox(height: 18),
          const Text(
            'Mục tiêu TOEIC',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          for (final (i, o) in Level.targetOptions.indexed)
            _OptionTile(
              key: Key('target-$i'),
              option: o,
              selected: _target == o.score,
              enabled: o.score > _start,
              color: AppColors.pink,
              onTap: () => setState(() => _target = o.score),
            ),
          const SizedBox(height: 18),
          GradientCard(
            gradient: AppColors.heroGradient,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🎯 $_start → ${preview.target}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${preview.stages.length} chặng · khoảng ${preview.totalWeeks} tuần nếu học 1 tiếng mỗi ngày.\n'
                  'Mỗi ngày ${preview.newWordsPerDay} từ mới, bài nghe/đọc dài ${preview.passageWords.$1}-${preview.passageWords.$2} từ.',
                  key: const Key('level-preview'),
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('level-save'),
            onPressed: valid ? _save : null,
            icon: const Icon(Icons.route_rounded),
            label: const Text('Tạo lộ trình'),
          ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final ScoreOption option;
  final bool selected;
  final bool enabled;
  final Color color;
  final VoidCallback onTap;
  const _OptionTile({
    super.key,
    required this.option,
    required this.selected,
    required this.color,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: selected ? color.withValues(alpha: 0.12) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? color : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 56,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: selected ? 1 : 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    Level.cefrOf(option.score),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: selected ? Colors.white : color,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.label,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        option.hint,
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                if (selected) Icon(Icons.check_circle_rounded, color: color),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
