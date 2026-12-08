import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/db.dart';
import '../services/reminder_service.dart';
import '../services/settings.dart';
import '../theme.dart';

/// Xác nhận vào học: ghi buổi học và tắt nhắc hôm nay.
Future<void> confirmStudyNow() async {
  if (!await AppDb.instance.confirmedOn(DateTime.now())) {
    await AppDb.instance.confirmStudy();
  }
  unawaited(ReminderService.instance.reschedule()); // chạy nền
}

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
    AppDb.instance.streak().then((v) {
      if (mounted) setState(() => _streak = v);
    });
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    await confirmStudyNow();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (widget.isRoot) {
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeShell()));
    } else {
      Navigator.of(context).pop(true);
    }
    messenger.showSnackBar(
      const SnackBar(content: Text('Đã tắt nhắc hôm nay. Học vui nhé! 🎉')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = TimeOfDay.now().format(context);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.isRoot)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      color: Colors.white,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                const Spacer(),
                const Text('📚', textAlign: TextAlign.center, style: TextStyle(fontSize: 88)),
                const SizedBox(height: 16),
                const Text('Đến giờ học rồi!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 32, fontWeight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 8),
                Text('Bây giờ là $now',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, color: Colors.white70)),
                const SizedBox(height: 24),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text('🔥 Chuỗi $_streak ngày',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                ),
                const Spacer(),
                FilledButton(
                  key: const Key('confirm-start'),
                  onPressed: _busy ? null : _confirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.violet,
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text('Bắt đầu học',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 14),
                Text(
                  'Chưa bấm thì app sẽ nhắc lại mỗi ${Settings.instance.intervalMinutes} phút.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
