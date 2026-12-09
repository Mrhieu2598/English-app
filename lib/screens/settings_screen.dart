import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/gemini_service.dart';
import '../services/reminder_service.dart';
import '../services/settings.dart';
import '../services/level.dart';
import '../services/widget_service.dart';
import '../theme.dart';
import 'level_screen.dart';
import 'roadmap_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final s = Settings.instance;
  final _gemini = TextEditingController();
  final _pixabay = TextEditingController();
  late final _model = TextEditingController(text: s.geminiModel);
  bool _showKeys = false;

  @override
  void initState() {
    super.initState();
    s.geminiKey().then((v) => _gemini.text = v ?? '');
    s.pixabayKey().then((v) => _pixabay.text = v ?? '');
  }

  @override
  void dispose() {
    _gemini.dispose();
    _pixabay.dispose();
    _model.dispose();
    super.dispose();
  }

  /// Lưu xong là cập nhật giao diện ngay; đặt lại lịch nhắc chạy nền.
  Future<void> _change(Future<void> Function() save) async {
    await save();
    if (mounted) setState(() {});
    unawaited(ReminderService.instance.reschedule());
  }

  String _fmt(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  Future<TimeOfDay?> _pick(int h, int m) => showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: h, minute: m),
  );

  Widget _timeChip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.violet.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: AppColors.violet,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const _Header('🎯 Trình độ và lộ trình'),
          _Section(
            children: [
              ListTile(
                key: const Key('set-level'),
                leading: const IconBubble(
                  icon: Icons.flag_rounded,
                  color: AppColors.pink,
                ),
                title: const Text('Trình độ → mục tiêu'),
                subtitle: Text(
                  s.levelChosen
                      ? 'TOEIC ${s.toeicStart} → ${s.toeicTarget} · đang ở ${Level.current.cefr}'
                      : 'Chưa chọn',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LevelScreen()),
                  );
                  if (mounted) setState(() {});
                },
              ),
              if (s.levelChosen)
                ListTile(
                  leading: const IconBubble(
                    icon: Icons.route_rounded,
                    color: AppColors.violet,
                  ),
                  title: const Text('Xem lộ trình'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RoadmapScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
          _Section(children: [
            ListTile(
              key: const Key('set-widget'),
              leading: const IconBubble(icon: Icons.widgets_rounded, color: AppColors.orange),
              title: const Text('Thêm widget ra màn hình chính'),
              subtitle: const Text('Từ của ngày, chuỗi ngày học, nút nghe'),
              trailing: const Icon(Icons.add_rounded),
              onTap: () async {
                await WidgetService.instance.update();
                final ok = await WidgetService.instance.requestPin();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok
                        ? 'Chọn "Thêm" trên hộp thoại để đặt widget.'
                        : 'Máy không hỗ trợ tự thêm. Giữ tay lên màn hình chính → Widget → Học tiếng Anh.')));
              },
            ),
          ]),
          const _Header('⏰ Nhắc giờ học'),
          _Section(
            children: [
              SwitchListTile(
                key: const Key('set-enabled'),
                secondary: const IconBubble(
                  icon: Icons.notifications_rounded,
                  color: AppColors.violet,
                ),
                title: const Text('Bật nhắc giờ học'),
                value: s.reminderEnabled,
                onChanged: (v) => _change(() => s.setReminderEnabled(v)),
              ),
              ListTile(
                leading: const IconBubble(
                  icon: Icons.schedule_rounded,
                  color: AppColors.blue,
                ),
                title: const Text('Giờ học'),
                trailing: _timeChip(_fmt(s.startHour, s.startMinute)),
                onTap: () async {
                  final t = await _pick(s.startHour, s.startMinute);
                  if (t != null) _change(() => s.setStart(t.hour, t.minute));
                },
              ),
              ListTile(
                leading: const IconBubble(
                  icon: Icons.repeat_rounded,
                  color: AppColors.orange,
                ),
                title: const Text('Nhắc lại sau mỗi'),
                trailing: DropdownButton<int>(
                  value: s.intervalMinutes,
                  underline: const SizedBox(),
                  borderRadius: BorderRadius.circular(16),
                  items: [5, 10, 15, 30]
                      .map(
                        (v) =>
                            DropdownMenuItem(value: v, child: Text('$v phút')),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _change(() => s.setIntervalMinutes(v));
                  },
                ),
              ),
              SwitchListTile(
                key: const Key('set-until'),
                secondary: const IconBubble(
                  icon: Icons.all_inclusive_rounded,
                  color: AppColors.pink,
                ),
                title: const Text('Nhắc mãi tới khi xác nhận'),
                subtitle: const Text('Tắt đi để dừng nhắc ở giờ chốt'),
                value: s.untilConfirmed,
                onChanged: (v) => _change(() => s.setUntilConfirmed(v)),
              ),
              if (!s.untilConfirmed)
                ListTile(
                  leading: const IconBubble(
                    icon: Icons.bedtime_rounded,
                    color: AppColors.teal,
                  ),
                  title: const Text('Giờ chốt (ngừng nhắc)'),
                  trailing: _timeChip(_fmt(s.cutoffHour, s.cutoffMinute)),
                  onTap: () async {
                    final t = await _pick(s.cutoffHour, s.cutoffMinute);
                    if (t != null) _change(() => s.setCutoff(t.hour, t.minute));
                  },
                ),
              ValueListenableBuilder<int?>(
                valueListenable: ReminderService.instance.scheduledCount,
                builder: (context, n, child) => ListTile(
                  leading: const IconBubble(
                    icon: Icons.campaign_rounded,
                    color: AppColors.green,
                  ),
                  title: const Text('Gửi thông báo thử ngay'),
                  subtitle: n == null
                      ? null
                      : Text('Đang có $n thông báo được hẹn trước'),
                  onTap: () async {
                    await ReminderService.instance.requestPermissions();
                    await ReminderService.instance.testNow();
                    unawaited(ReminderService.instance.reschedule());
                  },
                ),
              ),
            ],
          ),
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.yellow.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              '🔋 Máy Xiaomi, Oppo, Vivo, Samsung hay chặn thông báo để tiết kiệm pin. '
              'Vào Cài đặt máy > Ứng dụng > Học tiếng Anh > Pin: chọn "Không hạn chế", '
              'và bật "Tự khởi động" nếu có.',
            ),
          ),
          const _Header('📘 Học từ vựng'),
          _Section(
            children: [
              ListTile(
                leading: const IconBubble(
                  icon: Icons.auto_awesome_rounded,
                  color: AppColors.blue,
                ),
                title: const Text('Số từ mới mỗi ngày'),
                trailing: DropdownButton<int>(
                  value: s.newWordsPerDay,
                  underline: const SizedBox(),
                  borderRadius: BorderRadius.circular(16),
                  items: [5, 10, 15, 20]
                      .map(
                        (v) => DropdownMenuItem(value: v, child: Text('$v từ')),
                      )
                      .toList(),
                  onChanged: (v) async {
                    if (v == null) return;
                    await s.setNewWordsPerDay(v);
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
          const _Header('🔑 API key (lưu an toàn trên máy)'),
          _Section(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                key: const Key('set-gemini'),
                controller: _gemini,
                obscureText: !_showKeys,
                decoration: InputDecoration(
                  labelText: 'Gemini API key',
                  helperText: 'Bắt buộc cho Nói và chấm Writing. Lấy free ở aistudio.google.com/apikey',
                  helperMaxLines: 2,
                  fillColor: AppColors.background,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showKeys ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () => setState(() => _showKeys = !_showKeys),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _model,
                decoration: const InputDecoration(
                  labelText: 'Model Gemini',
                  helperText: 'Để trống = mặc định. App tự đổi model nếu model cũ bị ngừng.',
                  helperMaxLines: 2,
                  fillColor: AppColors.background,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _pixabay,
                obscureText: !_showKeys,
                decoration: const InputDecoration(
                  labelText: 'Pixabay API key (không bắt buộc)',
                  helperText:
                      'Để có ảnh minh hoạ thật. Không có thì app dùng emoji.',
                  helperMaxLines: 2,
                  fillColor: AppColors.background,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('set-save'),
                icon: const Icon(Icons.save_rounded),
                onPressed: () async {
                  await s.setGeminiKey(_gemini.text);
                  await s.setPixabayKey(_pixabay.text);
                  await s.setGeminiModel(
                    _model.text.trim().isEmpty
                        ? GeminiService.defaultModel
                        : _model.text,
                  );
                  _model.text = s.geminiModel;
                  if (context.mounted) {
                    FocusScope.of(context).unfocus();
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('Đã lưu ✅')));
                  }
                },
                label: const Text('Lưu'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
    ),
  );
}

class _Section extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  const _Section({
    required this.children,
    this.padding = const EdgeInsets.symmetric(vertical: 6),
  });
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
