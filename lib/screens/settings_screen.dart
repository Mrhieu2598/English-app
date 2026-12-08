import 'package:material_ui/material_ui.dart';

import '../services/gemini_service.dart';
import '../services/reminder_service.dart';
import '../services/settings.dart';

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
  int? _scheduled;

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

  Future<void> _apply() async {
    final n = await ReminderService.instance.reschedule();
    if (mounted) setState(() => _scheduled = n);
  }

  String _fmt(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  Future<TimeOfDay?> _pick(int h, int m) => showTimePicker(
      context: context, initialTime: TimeOfDay(hour: h, minute: m));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        children: [
          const _Header('Nhắc giờ học'),
          SwitchListTile(
            title: const Text('Bật nhắc giờ học'),
            value: s.reminderEnabled,
            onChanged: (v) async {
              await s.setReminderEnabled(v);
              await _apply();
            },
          ),
          ListTile(
            title: const Text('Giờ học'),
            trailing: Text(_fmt(s.startHour, s.startMinute),
                style: Theme.of(context).textTheme.titleMedium),
            onTap: () async {
              final t = await _pick(s.startHour, s.startMinute);
              if (t == null) return;
              await s.setStart(t.hour, t.minute);
              await _apply();
            },
          ),
          ListTile(
            title: const Text('Nhắc lại sau mỗi'),
            trailing: DropdownButton<int>(
              value: s.intervalMinutes,
              items: [5, 10, 15, 30]
                  .map((v) => DropdownMenuItem(value: v, child: Text('$v phút')))
                  .toList(),
              onChanged: (v) async {
                if (v == null) return;
                await s.setIntervalMinutes(v);
                await _apply();
              },
            ),
          ),
          SwitchListTile(
            title: const Text('Nhắc mãi cho tới khi xác nhận'),
            subtitle: const Text('Tắt đi để dừng nhắc ở giờ chốt'),
            value: s.untilConfirmed,
            onChanged: (v) async {
              await s.setUntilConfirmed(v);
              await _apply();
            },
          ),
          if (!s.untilConfirmed)
            ListTile(
              title: const Text('Giờ chốt (ngừng nhắc)'),
              trailing: Text(_fmt(s.cutoffHour, s.cutoffMinute),
                  style: Theme.of(context).textTheme.titleMedium),
              onTap: () async {
                final t = await _pick(s.cutoffHour, s.cutoffMinute);
                if (t == null) return;
                await s.setCutoff(t.hour, t.minute);
                await _apply();
              },
            ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Gửi thông báo thử ngay'),
            subtitle: _scheduled == null
                ? null
                : Text('Đã đặt $_scheduled thông báo sắp tới'),
            onTap: () async {
              await ReminderService.instance.requestPermissions();
              await ReminderService.instance.testNow();
              await _apply();
            },
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Máy Xiaomi, Oppo, Vivo, Samsung hay chặn thông báo để tiết kiệm pin. '
              'Vào Cài đặt máy > Ứng dụng > Học tiếng Anh > Pin: chọn "Không hạn chế", '
              'và bật "Tự khởi động" nếu có.',
            ),
          ),
          const _Header('Học từ vựng'),
          ListTile(
            title: const Text('Số từ mới mỗi ngày'),
            trailing: DropdownButton<int>(
              value: s.newWordsPerDay,
              items: [5, 10, 15, 20]
                  .map((v) => DropdownMenuItem(value: v, child: Text('$v từ')))
                  .toList(),
              onChanged: (v) async {
                if (v == null) return;
                await s.setNewWordsPerDay(v);
                setState(() {});
              },
            ),
          ),
          const _Header('API key (lưu an toàn trên máy, không nằm trong code)'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _gemini,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Gemini API key (bắt buộc cho Nói và chấm Writing)',
                helperText: 'Lấy miễn phí tại aistudio.google.com/apikey',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _model,
              decoration: const InputDecoration(
                labelText: 'Model Gemini',
                helperText: 'Để trống = mặc định. App tự đổi model nếu model cũ bị ngừng.',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _pixabay,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Pixabay API key (không bắt buộc, để có ảnh minh hoạ)',
                helperText: 'Không có key thì app dùng emoji',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () async {
                await s.setGeminiKey(_gemini.text);
                await s.setPixabayKey(_pixabay.text);
                await s.setGeminiModel(_model.text.trim().isEmpty
                    ? GeminiService.defaultModel
                    : _model.text);
                _model.text = s.geminiModel;
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Đã lưu key')));
                }
              },
              child: const Text('Lưu key'),
            ),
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
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w600)),
      );
}
