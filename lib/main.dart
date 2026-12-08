import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/confirm_screen.dart';
import 'screens/home_screen.dart';
import 'screens/scenarios_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tests_screen.dart';
import 'screens/topics_screen.dart';
import 'services/db.dart';
import 'services/media_service.dart';
import 'services/reminder_service.dart';
import 'services/settings.dart';
import 'theme.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void openConfirmScreen() {
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => const ConfirmScreen()),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Chỉ chờ những thứ cần để vẽ màn hình đầu tiên (nhanh).
  await Settings.instance.load();
  await AppDb.instance.open();
  await ReminderService.instance.init((payload) {
    if (payload == ReminderService.confirmPayload) openConfirmScreen();
  });
  final fromNotification =
      await ReminderService.instance.launchedFromNotification();
  runApp(EnglishApp(openConfirm: fromNotification));
  // Phần còn lại chạy nền sau khi app đã hiện lên.
  unawaited(MediaService.instance.init());
  unawaited(ReminderService.instance.reschedule());
}

class EnglishApp extends StatelessWidget {
  final bool openConfirm;
  const EnglishApp({super.key, required this.openConfirm});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Học tiếng Anh',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: openConfirm ? const ConfirmScreen(isRoot: true) : const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final _homeKey = GlobalKey<HomeScreenState>();
  final _topicsKey = GlobalKey<TopicsScreenState>();
  bool _askedPermissions = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_askedPermissions) return;
      _askedPermissions = true;
      await ReminderService.instance.requestPermissions();
      unawaited(ReminderService.instance.reschedule());
    });
  }

  void goTab(int i) {
    setState(() => _tab = i);
    if (i == 0) _homeKey.currentState?.refresh();
    if (i == 1) _topicsKey.currentState?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(key: _homeKey, onGoTab: goTab),
      TopicsScreen(key: _topicsKey),
      const ScenariosScreen(),
      const TestsScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: goTab,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: AppColors.violet),
              label: 'Trang chủ'),
          NavigationDestination(
              icon: Icon(Icons.style_outlined),
              selectedIcon: Icon(Icons.style_rounded, color: AppColors.blue),
              label: 'Từ vựng'),
          NavigationDestination(
              icon: Icon(Icons.mic_none_rounded),
              selectedIcon: Icon(Icons.mic_rounded, color: AppColors.orange),
              label: 'Nói'),
          NavigationDestination(
              icon: Icon(Icons.quiz_outlined),
              selectedIcon: Icon(Icons.quiz_rounded, color: AppColors.pink),
              label: 'Test'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded, color: AppColors.teal),
              label: 'Cài đặt'),
        ],
      ),
    );
  }
}
