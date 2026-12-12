import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/progress.dart';
import '../services/settings.dart';
import '../theme.dart';

/// Tiến độ: điểm TOEIC ước tính, biểu đồ phút học và số từ mỗi ngày,
/// mục tiêu tuần và huy hiệu.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  bool _loaded = false;
  int _days = 7;
  List<DayStat> _stats = [];
  List<WeeklyGoal> _goals = [];
  ProgressSnapshot _snap = const ProgressSnapshot();
  (int, int, int) _toeic = (0, 0, 0);
  int _due = 0, _dueTomorrow = 0, _mistakes = 0;
  Map<int, (int, int)> _parts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await ActivityTracker.instance.flush();
    final fresh = await Progress.check();
    final db = AppDb.instance;
    final stats = await db.recentStats(_days);
    final goals = await Progress.weeklyGoals();
    final snap = await Progress.snapshot();
    final toeic = await Progress.toeicEstimate();
    final due = await db.countDue();
    final dueT = await db.countDueTomorrow();
    final mistakes = await db.countMistakes();
    final parts = await db.toeicPartStats();
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _goals = goals;
      _snap = snap;
      _toeic = toeic;
      _due = due;
      _dueTomorrow = dueT;
      _mistakes = mistakes;
      _parts = parts;
      _loaded = true;
    });
    if (fresh.isNotEmpty) showBadgeUnlocked(context, fresh);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tiến độ của bạn')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                key: const Key('progress-list'),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  _toeicCard(),
                  const SizedBox(height: 12),
                  _totals(),
                  const _Title('📅', 'Mục tiêu tuần này'),
                  WeeklyGoalsCard(goals: _goals),
                  _chartHeader(),
                  _ChartCard(
                    key: const Key('chart-minutes'),
                    title: 'Phút học mỗi ngày',
                    unit: 'phút',
                    color: AppColors.violet,
                    days: [for (final d in _stats) d.day],
                    values: [for (final d in _stats) d.minutes],
                  ),
                  const SizedBox(height: 12),
                  _ChartCard(
                    key: const Key('chart-words'),
                    title: 'Từ mới mỗi ngày',
                    unit: 'từ',
                    color: AppColors.blue,
                    days: [for (final d in _stats) d.day],
                    values: [for (final d in _stats) d.newWords],
                  ),
                  if (_parts.isNotEmpty) ...[
                    const _Title('📝', 'TOEIC mini theo Part'),
                    _partsCard(),
                  ],
                  const _Title('🏅', 'Huy hiệu'),
                  _badges(),
                ],
              ),
            ),
    );
  }

  Widget _toeicCard() {
    final (est, answered, correct) = _toeic;
    final s = Settings.instance;
    final enough = answered >= 10;
    return GradientCard(
      key: const Key('toeic-estimate'),
      gradient: AppColors.heroGradient,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Điểm TOEIC ước tính', style: TextStyle(color: Colors.white70, fontSize: 15)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$est',
                  style: const TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.w900, height: 1.1)),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('mục tiêu ${s.toeicTarget}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            enough
                ? 'Ước tính sơ bộ từ $answered câu TOEIC mini gần nhất (đúng ${(correct * 100 / answered).round()}%) và điểm khởi đầu ${s.toeicStart}.'
                : 'Đang lấy theo điểm khởi đầu bạn chọn. Làm vài đề TOEIC mini để app ước tính sát hơn.',
            style: const TextStyle(color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _totals() {
    final items = [
      ('📚', '${_snap.learned}', 'từ đã học'),
      ('🧠', '${_snap.known}', 'từ thuộc hẳn'),
      ('🔥', '${_snap.streak}', 'ngày liên tiếp'),
      ('⏰', _hours(_snap.minutesTotal), 'tổng giờ học'),
      ('🔁', '$_due', 'từ đến hạn ôn${_dueTomorrow > 0 ? ' · mai $_dueTomorrow' : ''}'),
      ('🩹', '$_mistakes', 'lỗi cần sửa'),
    ];
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 134,
      ),
      children: [
        for (final (e, v, l) in items)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(e, style: const TextStyle(fontSize: 22)),
                FittedBox(child: Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
                Text(l,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
      ],
    );
  }

  static String _hours(int minutes) =>
      minutes < 60 ? '$minutes\'' : '${minutes ~/ 60}h${(minutes % 60).toString().padLeft(2, '0')}';

  Widget _chartHeader() => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 0, 10),
        child: Row(
          children: [
            const Expanded(
              child: Text('📈  Biểu đồ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            SegmentedButton<int>(
              key: const Key('chart-range'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 7, label: Text('7 ngày')),
                ButtonSegment(value: 30, label: Text('30 ngày')),
              ],
              selected: {_days},
              onSelectionChanged: (v) {
                _days = v.first;
                _load();
              },
            ),
          ],
        ),
      );

  Widget _partsCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (var p = 1; p <= 7; p++)
                if (_parts[p] != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(width: 60, child: Text('Part $p', style: const TextStyle(fontWeight: FontWeight.w700))),
                        Expanded(
                          child: RoundProgress(
                              value: _parts[p]!.$1 / max(1, _parts[p]!.$2), color: const Color(0xFF0EA5E9)),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 44,
                          child: Text('${(_parts[p]!.$1 * 100 / max(1, _parts[p]!.$2)).round()}%',
                              textAlign: TextAlign.right),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 4),
              const Text('Part nào thấp nhất thì nên luyện thêm phần đó.',
                  style: TextStyle(color: Colors.black54, fontSize: 13)),
            ],
          ),
        ),
      );

  Widget _badges() {
    final have = Settings.instance.badges;
    return GridView(
      key: const Key('badges'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 162,
      ),
      children: [
        for (final b in Progress.badges)
          Tooltip(
            message: b.how,
            triggerMode: TooltipTriggerMode.tap,
            child: Container(
              key: Key('badge-${b.id}'),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: have.containsKey(b.id) ? AppColors.yellow.withValues(alpha: 0.25) : Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Opacity(
                    opacity: have.containsKey(b.id) ? 1 : 0.25,
                    child: Text(b.emoji, style: const TextStyle(fontSize: 32)),
                  ),
                  const SizedBox(height: 4),
                  Text(b.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: have.containsKey(b.id) ? AppColors.ink : Colors.black38)),
                  Text(have.containsKey(b.id) ? 'Đã mở' : b.how,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Thẻ 3 mục tiêu tuần, dùng ở Trang chủ và màn Tiến độ.
class WeeklyGoalsCard extends StatelessWidget {
  final List<WeeklyGoal> goals;
  final VoidCallback? onTap;
  const WeeklyGoalsCard({super.key, required this.goals, this.onTap});

  @override
  Widget build(BuildContext context) {
    final met = goals.where((g) => g.met).length;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      met == goals.length ? '🏆 Đã đạt đủ mục tiêu tuần!' : 'Mục tiêu tuần: đạt $met/${goals.length}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppColors.violet),
                ],
              ),
              const SizedBox(height: 6),
              for (final g in goals)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(g.met ? '✅' : g.emoji, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 128,
                        child: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: RoundProgress(value: g.ratio, color: g.met ? AppColors.green : AppColors.violet),
                      ),
                      const SizedBox(width: 8),
                      Text('${min(g.done, 999)}/${g.target}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Báo mở huy hiệu mới (thanh báo dưới màn hình, không chặn thao tác).
void showBadgeUnlocked(BuildContext context, List<AppBadge> badges) {
  if (badges.isEmpty) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    key: const Key('badge-snack'),
    duration: const Duration(seconds: 4),
    content: Text(
        '${badges.map((b) => b.emoji).join(' ')}  Huy hiệu mới: ${badges.map((b) => b.name).join(', ')}!',
        style: const TextStyle(fontSize: 15)),
  ));
}

class _Title extends StatelessWidget {
  final String emoji, title;
  const _Title(this.emoji, this.title);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 0, 10),
        child: Text('$emoji  $title', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      );
}

/// Biểu đồ cột một chuỗi số liệu theo ngày. Chạm vào cột để xem số.
class _ChartCard extends StatelessWidget {
  final String title, unit;
  final Color color;
  final List<DateTime> days;
  final List<int> values;
  const _ChartCard({
    super.key,
    required this.title,
    required this.unit,
    required this.color,
    required this.days,
    required this.values,
  });

  static const _weekday = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  Widget build(BuildContext context) {
    final top = max(1, values.fold(0, max));
    final total = values.fold(0, (a, b) => a + b);
    final avg = values.isEmpty ? 0 : (total / values.length).round();
    final dense = values.length > 10;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('Tổng $total $unit · trung bình $avg $unit/ngày · hôm nay ${values.isEmpty ? 0 : values.last}',
                style: const TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 12),
            SizedBox(
              height: 130,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < values.length; i++)
                    Expanded(
                      child: Tooltip(
                        message: '${days[i].day}/${days[i].month}: ${values[i]} $unit',
                        triggerMode: TooltipTriggerMode.tap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (!dense && values[i] > 0)
                                Text('${values[i]}',
                                    style: const TextStyle(fontSize: 11, color: Colors.black54)),
                              Container(
                                height: max(values[i] > 0 ? 3.0 : 1.0, 100.0 * values[i] / top),
                                margin: EdgeInsets.symmetric(horizontal: dense ? 0 : 6),
                                decoration: BoxDecoration(
                                  color: values[i] > 0 ? color : Colors.black12,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 4),
            Row(
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Text(
                      dense
                          ? (i % 5 == 4 || i == days.length - 1 ? '${days[i].day}' : '')
                          : _weekday[days[i].weekday - 1],
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: Colors.black45),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
