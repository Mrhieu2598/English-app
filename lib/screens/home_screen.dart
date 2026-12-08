import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/reminder_service.dart';
import '../services/settings.dart';
import 'confirm_screen.dart';
import 'learn_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  int _streak = 0;
  int _due = 0;
  int _learned = 0;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    refresh();
    // Lần đầu mở app: xin quyền thông báo và báo thức.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ReminderService.instance.requestPermissions();
      await ReminderService.instance.reschedule();
    });
  }

  Future<void> refresh() async {
    final db = AppDb.instance;
    final streak = await db.streak();
    final due = (await db.dueWords()).length;
    final learned = (await db.learnedWords()).length;
    final confirmed = await db.confirmedOn(DateTime.now());
    if (!mounted) return;
    setState(() {
      _streak = streak;
      _due = due;
      _learned = learned;
      _confirmed = confirmed;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.instance;
    final start =
        '${s.startHour.toString().padLeft(2, '0')}:${s.startMinute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: const Text('Học tiếng Anh mỗi ngày')),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Text('🔥', style: TextStyle(fontSize: 32)),
                title: Text('Chuỗi $_streak ngày'),
                subtitle: Text('Đã học $_learned từ · Giờ học: $start'),
              ),
            ),
            if (!_confirmed)
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.alarm),
                  title: const Text('Hôm nay chưa xác nhận vào học'),
                  subtitle: const Text('Bấm để xác nhận và tắt nhắc nhở hôm nay'),
                  onTap: () => _open(const ConfirmScreen()),
                ),
              ),
            const SizedBox(height: 8),
            Text('Kế hoạch hôm nay', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.fiber_new),
                title: Text('Học ${s.newWordsPerDay} từ mới'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final words = await AppDb.instance.newWords(s.newWordsPerDay);
                  if (words.isEmpty) return;
                  _open(LearnScreen(title: 'Từ mới hôm nay', words: words));
                },
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.replay),
                title: Text('Ôn $_due từ đến hạn'),
                trailing: const Icon(Icons.chevron_right),
                enabled: _due > 0,
                onTap: () async {
                  final words = await AppDb.instance.dueWords();
                  _open(LearnScreen(title: 'Ôn tập', words: words));
                },
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Gợi ý 1 tiếng: 20 phút từ vựng, 20 phút nói với AI, 20 phút làm test.',
            ),
          ],
        ),
      ),
    );
  }
}
