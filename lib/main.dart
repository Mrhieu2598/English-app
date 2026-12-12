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
import 'services/progress.dart';
import 'services/reminder_service.dart';
import 'services/settings.dart';
import 'services/widget_service.dart';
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
  final fromNotification = await ReminderService.instance
      .launchedFromNotification();
  runApp(EnglishApp(openConfirm: fromNotification));
  // Phần còn lại chạy nền sau khi app đã hiện lên.
  unawaited(MediaService.instance.init());
  unawaited(ReminderService.instance.reschedule());
  unawaited(WidgetService.instance.update());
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

class HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  final _homeKey = GlobalKey<HomeScreenState>();
  final _topicsKey = GlobalKey<TopicsScreenState>();
  bool _askedPermissions = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ActivityTracker.instance.resume(); // đếm phút học
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_askedPermissions) return;
      _askedPermissions = true;
      // Bấm nút "Nghe" trên widget: mở app và đọc từ đó.
      unawaited(WidgetService.instance.listen((w) => MediaService.instance.speak(w)));
      await ReminderService.instance.requestPermissions();
      unawaited(ReminderService.instance.reschedule());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ActivityTracker.instance.resume();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      ActivityTracker.instance.pause();
    }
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
      TestsScreen(
        key: ValueKey(
          'tests-${Settings.instance.toeicStart}-${Settings.instance.stageIndex}',
        ),
      ),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: AppNavBar(selected: _tab, onSelect: goTab),
    );
  }
}

/// Một mục trên thanh điều hướng dưới.
class NavItem {
  final IconData icon, selectedIcon;
  final String label;
  final List<Color> colors;
  const NavItem(this.icon, this.selectedIcon, this.label, this.colors);
}

/// Thanh điều hướng dưới: mục đang chọn có nền gradient bo tròn, icon trắng
/// nảy lên nhẹ; mục khác là icon viền xám.
class AppNavBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const AppNavBar({super.key, required this.selected, required this.onSelect});

  static const items = [
    NavItem(Icons.home_outlined, Icons.home_rounded, 'Trang chủ', [
      AppColors.violet,
      Color(0xFF9F7AEA),
    ]),
    NavItem(
      Icons.auto_stories_outlined,
      Icons.auto_stories_rounded,
      'Từ vựng',
      [AppColors.blue, AppColors.teal],
    ),
    NavItem(
      Icons.record_voice_over_outlined,
      Icons.record_voice_over_rounded,
      'Nói',
      [AppColors.orange, AppColors.pink],
    ),
    NavItem(Icons.fact_check_outlined, Icons.fact_check_rounded, 'Test', [
      AppColors.pink,
      AppColors.violet,
    ]),
    NavItem(Icons.tune_outlined, Icons.tune_rounded, 'Cài đặt', [
      AppColors.teal,
      AppColors.green,
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 20,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
          child: Row(
            children: [
              for (final (i, it) in items.indexed)
                Expanded(
                  child: _NavButton(
                    item: it,
                    selected: i == selected,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = item.colors.first;
    return Semantics(
      selected: selected,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              width: selected ? 54 : 44,
              height: 34,
              transform: Matrix4.translationValues(0, selected ? -2 : 0, 0),
              decoration: BoxDecoration(
                gradient: selected ? LinearGradient(colors: item.colors) : null,
                borderRadius: BorderRadius.circular(17),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: c.withValues(alpha: 0.4),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                selected ? item.selectedIcon : item.icon,
                size: 24,
                color: selected ? Colors.white : Colors.black45,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? c : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
