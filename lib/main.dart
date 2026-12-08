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

final navigatorKey = GlobalKey<NavigatorState>();

void openConfirmScreen() {
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => const ConfirmScreen()),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Settings.instance.load();
  await AppDb.instance.open();
  await MediaService.instance.init();
  await ReminderService.instance.init((payload) {
    if (payload == ReminderService.confirmPayload) openConfirmScreen();
  });
  // Mỗi lần mở app: đặt lại chuỗi nhắc cho chắc.
  await ReminderService.instance.reschedule();
  final fromNotification =
      await ReminderService.instance.launchedFromNotification();
  runApp(EnglishApp(openConfirm: fromNotification));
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: openConfirm ? const ConfirmScreen(isRoot: true) : const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final _homeKey = GlobalKey<HomeScreenState>();

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(key: _homeKey),
      const TopicsScreen(),
      const ScenariosScreen(),
      const TestsScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 0) _homeKey.currentState?.refresh();
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Trang chủ'),
          NavigationDestination(icon: Icon(Icons.style_outlined), label: 'Từ vựng'),
          NavigationDestination(icon: Icon(Icons.record_voice_over_outlined), label: 'Nói'),
          NavigationDestination(icon: Icon(Icons.quiz_outlined), label: 'Test'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Cài đặt'),
        ],
      ),
    );
  }
}
