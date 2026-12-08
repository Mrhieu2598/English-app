import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/db.dart';
import '../services/reminder_service.dart';

/// Màn hình mở ra khi bấm vào thông báo nhắc học.
class ConfirmScreen extends StatefulWidget {
  /// true khi app được mở thẳng vào màn hình này từ thông báo.
  final bool isRoot;
  const ConfirmScreen({super.key, this.isRoot = false});

  @override
  State<ConfirmScreen> createState() => _ConfirmScreenState();
}

class _ConfirmScreenState extends State<ConfirmScreen> {
  int _streak = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AppDb.instance.streak().then((v) => setState(() => _streak = v));
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    if (!await AppDb.instance.confirmedOn(DateTime.now())) {
      await AppDb.instance.confirmStudy();
    }
    await ReminderService.instance.reschedule(); // tắt nhắc hôm nay
    if (!mounted) return;
    if (widget.isRoot) {
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeShell()));
    } else {
      Navigator.of(context).pop();
    }
    ScaffoldMessenger.of(navigatorKey.currentContext!).showSnackBar(
      const SnackBar(content: Text('Đã tắt nhắc hôm nay. Học vui nhé!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = TimeOfDay.now().format(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('📚', textAlign: TextAlign.center, style: TextStyle(fontSize: 72)),
              const SizedBox(height: 16),
              Text('Đến giờ học rồi!',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text('Bây giờ là $now · Chuỗi hiện tại: $_streak ngày',
                  textAlign: TextAlign.center),
              const SizedBox(height: 40),
              FilledButton(
                onPressed: _busy ? null : _confirm,
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 20)),
                child: const Text('Bắt đầu học', style: TextStyle(fontSize: 20)),
              ),
              const SizedBox(height: 12),
              const Text(
                'Chưa bấm thì app sẽ nhắc lại mỗi 10 phút.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
