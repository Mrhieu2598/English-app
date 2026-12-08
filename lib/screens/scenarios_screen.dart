import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'chat_screen.dart';

class Scenario {
  final String emoji, name, subtitle, prompt;
  final Color color;
  const Scenario(this.emoji, this.name, this.subtitle, this.color, this.prompt);
}

class ScenariosScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nói chuyện với AI')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          GradientCard(
            gradient: const LinearGradient(colors: [AppColors.orange, AppColors.pink]),
            child: const Row(
              children: [
                Text('🎙️', style: TextStyle(fontSize: 40)),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Chọn một tình huống, bấm micro và nói. AI sẽ trả lời, đọc to và sửa lỗi cho bạn.',
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final (i, sc) in scenarios.indexed)
            Card(
              key: Key('scenario-$i'),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: IconBubble(emoji: sc.emoji, color: sc.color),
                title: Text(sc.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(sc.subtitle),
                trailing: Icon(Icons.chevron_right_rounded, color: sc.color),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ChatScreen(scenario: sc))),
              ),
            ),
        ],
      ),
    );
  }
}
