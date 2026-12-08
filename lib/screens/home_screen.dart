import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'confirm_screen.dart';
import 'learn_screen.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tab) onGoTab;
  const HomeScreen({super.key, required this.onGoTab});
  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  int _streak = 0;
  int _due = 0;
  int _learned = 0;
  int _newLeft = 0;
  bool _confirmed = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final db = AppDb.instance;
    final results = await Future.wait([
      db.streak(),
      db.countDue(),
      db.countLearned(),
      db.countNew(),
    ]);
    final confirmed = await db.confirmedOn(DateTime.now());
    if (!mounted) return;
    setState(() {
      _streak = results[0];
      _due = results[1];
      _learned = results[2];
      _newLeft = results[3];
      _confirmed = confirmed;
      _loaded = true;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    refresh();
  }

  Future<void> _confirm() async {
    await confirmStudyNow();
    await refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã tắt nhắc hôm nay. Học vui nhé! 🎉')),
    );
  }

  Future<void> _learnNew() async {
    final words = await AppDb.instance.newWords(
      Settings.instance.newWordsPerDay,
    );
    if (!mounted) return;
    if (words.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bạn đã học hết kho từ rồi! 🎉')),
      );
      return;
    }
    _open(LearnScreen(title: 'Từ mới hôm nay', words: words));
  }

  Future<void> _review() async {
    final words = await AppDb.instance.dueWords();
    if (!mounted) return;
    if (words.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chưa có từ nào đến hạn ôn. Học từ mới nhé!'),
        ),
      );
      return;
    }
    _open(LearnScreen(title: 'Ôn tập', words: words));
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return 'Chào buổi sáng ☀️';
    if (h < 18) return 'Chào buổi chiều 🌤️';
    return 'Chào buổi tối 🌙';
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.instance;
    final start =
        '${s.startHour.toString().padLeft(2, '0')}:${s.startMinute.toString().padLeft(2, '0')}';
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Text(
                _greeting(),
                style: const TextStyle(fontSize: 15, color: Colors.black54),
              ),
              const SizedBox(height: 4),
              const Text(
                'Học tiếng Anh mỗi ngày',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              GradientCard(
                gradient: AppColors.heroGradient,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('🔥', style: TextStyle(fontSize: 44)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$_streak ngày liên tiếp',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Đã học $_learned từ · Giờ học $start',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: !_loaded
                          ? const SizedBox(height: 52)
                          : _confirmed
                          ? Container(
                              key: const ValueKey('done'),
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Text(
                                '✅ Hôm nay đã vào học. Giỏi lắm!',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            )
                          : SizedBox(
                              key: const ValueKey('todo'),
                              width: double.infinity,
                              child: FilledButton(
                                key: const Key('home-confirm'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.violet,
                                ),
                                onPressed: _confirm,
                                child: const Text('Bắt đầu học hôm nay'),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Hôm nay học gì?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              // Hai hàng, mỗi hàng 2 ô; ô tự cao theo nội dung (không tràn trên máy nhỏ).
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _ActionTile(
                        key: const Key('tile-new'),
                        color: AppColors.blue,
                        icon: Icons.auto_awesome_rounded,
                        title: 'Từ mới',
                        subtitle: _newLeft == 0
                            ? 'Đã học hết'
                            : '${s.newWordsPerDay} từ hôm nay',
                        onTap: _learnNew,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionTile(
                        key: const Key('tile-review'),
                        color: AppColors.green,
                        icon: Icons.replay_rounded,
                        title: 'Ôn tập',
                        subtitle: '$_due từ đến hạn',
                        onTap: _review,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _ActionTile(
                        key: const Key('tile-talk'),
                        color: AppColors.orange,
                        icon: Icons.mic_rounded,
                        title: 'Nói với AI',
                        subtitle: '8 tình huống',
                        onTap: () => widget.onGoTab(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionTile(
                        key: const Key('tile-test'),
                        color: AppColors.pink,
                        icon: Icons.quiz_rounded,
                        title: 'Làm test',
                        subtitle: 'Listening · Writing',
                        onTap: () => widget.onGoTab(3),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.yellow.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    Text('💡', style: TextStyle(fontSize: 24)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Gợi ý 1 tiếng: 20 phút từ vựng, 20 phút nói với AI, 20 phút làm test.',
                      ),
                    ),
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

class _ActionTile extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ActionTile({
    super.key,
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBubble(icon: icon, color: color),
              const SizedBox(height: 28),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
