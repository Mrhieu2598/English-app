import 'package:material_ui/material_ui.dart';

import 'chat_screen.dart';

class ScenariosScreen extends StatelessWidget {
  const ScenariosScreen({super.key});

  static const scenarios = [
    ('🙋', 'Giới thiệu bản thân', 'Meeting a new colleague on the first day at work. Ask about name, job, hometown and hobbies.'),
    ('💼', 'Phỏng vấn xin việc', 'A job interview in English. You are the interviewer, ask simple questions about experience and skills.'),
    ('🍽️', 'Gọi món ở nhà hàng', 'At a restaurant. You are the waiter taking an order.'),
    ('🏨', 'Nhận phòng khách sạn', 'At a hotel reception. You are the receptionist helping the guest check in.'),
    ('🗺️', 'Hỏi đường', 'On the street. The learner is a tourist asking for directions; you are a local.'),
    ('📅', 'Họp nhóm', 'A short team meeting about the schedule of a project. You are the team leader.'),
    ('🛍️', 'Mua sắm', 'In a clothes shop. You are the shop assistant.'),
    ('☕', 'Nói chuyện tự do', 'A casual chat between friends about daily life, weekend and hobbies.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nói chuyện với AI')),
      body: ListView(
        children: [
          for (final (emoji, name, prompt) in scenarios)
            ListTile(
              leading: Text(emoji, style: const TextStyle(fontSize: 28)),
              title: Text(name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ChatScreen(title: name, scenario: prompt))),
            ),
        ],
      ),
    );
  }
}
