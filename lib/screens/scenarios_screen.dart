import 'package:material_ui/material_ui.dart';

import '../services/settings.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'live_chat_screen.dart';

class Scenario {
  final String emoji, name, subtitle, prompt;
  final Color color;
  const Scenario(this.emoji, this.name, this.subtitle, this.color, this.prompt);
}

class ScenariosScreen extends StatefulWidget {
  const ScenariosScreen({super.key});

  static const scenarios = [
    Scenario('🙋', 'Giới thiệu bản thân', 'Ngày đầu đi làm', AppColors.violet,
        'Meeting a new colleague on the first day at work. Ask about name, job, hometown and hobbies.'),
    Scenario('💼', 'Phỏng vấn xin việc', 'AI là người phỏng vấn', AppColors.blue,
        'A job interview in English. You are the interviewer, ask simple questions about experience and skills.'),
    Scenario('🍽️', 'Gọi món ở nhà hàng', 'AI là phục vụ', AppColors.red,
        'At a restaurant. You are the waiter taking an order.'),
    Scenario('🏨', 'Nhận phòng khách sạn', 'AI là lễ tân', AppColors.orange,
        'At a hotel reception. You are the receptionist helping the guest check in.'),
    Scenario('🗺️', 'Hỏi đường', 'Bạn là khách du lịch', AppColors.teal,
        'On the street. The learner is a tourist asking for directions; you are a local.'),
    Scenario('📅', 'Họp nhóm', 'AI là trưởng nhóm', Color(0xFF5F3DC4),
        'A short team meeting about the schedule of a project. You are the team leader.'),
    Scenario('🛍️', 'Mua sắm', 'AI là nhân viên bán hàng', AppColors.pink,
        'In a clothes shop. You are the shop assistant.'),
    Scenario('☕', 'Nói chuyện tự do', 'Chuyện hằng ngày', AppColors.green,
        'A casual chat between friends about daily life, weekend and hobbies.'),
  ];

  @override
  State<ScenariosScreen> createState() => _ScenariosScreenState();
}

class _ScenariosScreenState extends State<ScenariosScreen> {
  String get _mode => Settings.instance.chatMode;

  void _open(Scenario sc) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _mode == 'live' ? LiveChatScreen(scenario: sc) : ChatScreen(scenario: sc),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final live = _mode == 'live';
    return Scaffold(
      appBar: AppBar(title: const Text('Nói chuyện với AI')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          GradientCard(
            gradient: const LinearGradient(colors: [AppColors.orange, AppColors.pink]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(live ? '🎧' : '🎙️', style: const TextStyle(fontSize: 36)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        live
                            ? 'Nói live: cứ nói tự nhiên, AI nghe và trả lời ngay bằng giọng, không cần bấm gửi.'
                            : 'Bấm micro để nói (hoặc gõ), xem lại chữ rồi gửi. AI sửa lỗi từng câu.',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  key: const Key('chat-mode'),
                  style: SegmentedButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    foregroundColor: Colors.white,
                    selectedBackgroundColor: Colors.white,
                    selectedForegroundColor: AppColors.orange,
                    side: const BorderSide(color: Colors.white),
                  ),
                  segments: const [
                    ButtonSegment(
                        value: 'live', icon: Icon(Icons.graphic_eq_rounded), label: Text('Nói live')),
                    ButtonSegment(
                        value: 'push', icon: Icon(Icons.touch_app_rounded), label: Text('Bấm để nói')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (v) async {
                    await Settings.instance.setChatMode(v.first);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final (i, sc) in ScenariosScreen.scenarios.indexed)
            Card(
              key: Key('scenario-$i'),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: IconBubble(emoji: sc.emoji, color: sc.color),
                title: Text(sc.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(sc.subtitle),
                trailing: Icon(Icons.chevron_right_rounded, color: sc.color),
                onTap: () => _open(sc),
              ),
            ),
        ],
      ),
    );
  }
}
