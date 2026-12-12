import 'package:material_ui/material_ui.dart';

import '../services/settings.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'live_chat_screen.dart';
import 'shadowing_screen.dart';

class Scenario {
  final String emoji, name, subtitle, prompt;
  final Color color;
  /// Nhiệm vụ của người học (tiếng Việt), hiện ở đầu buổi và dùng để chấm.
  final List<String> mission;
  /// Mục tiêu bằng tiếng Anh, gửi cho AI.
  final String goalEn;
  const Scenario(this.emoji, this.name, this.subtitle, this.color, this.prompt,
      {this.mission = const [], this.goalEn = ''});

  /// Đề bài gửi cho AI: tình huống + mục tiêu của người học.
  String get fullPrompt => goalEn.isEmpty
      ? prompt
      : "$prompt The learner's goal: $goalEn. Stay in your role the whole time and "
          'gently lead the learner to complete the goal step by step.';
}

class ScenariosScreen extends StatefulWidget {
  const ScenariosScreen({super.key});

  static const scenarios = [
    Scenario('🙋', 'Giới thiệu bản thân', 'Ngày đầu đi làm', AppColors.violet,
        'Meeting a new colleague on the first day at work. Ask about name, job, hometown and hobbies.',
        mission: ['Chào và nói tên của bạn', 'Nói bạn làm nghề gì, ở đâu', 'Hỏi lại đồng nghiệp 1 câu'],
        goalEn: 'introduce themselves (name, job, hometown) and ask the colleague one question'),
    Scenario('💼', 'Phỏng vấn xin việc', 'AI là người phỏng vấn', AppColors.blue,
        'A job interview in English. You are the interviewer, ask simple questions about experience and skills.',
        mission: ['Giới thiệu ngắn về bản thân', 'Kể 1 kinh nghiệm hoặc kỹ năng', 'Nói vì sao muốn làm việc này', 'Hỏi nhà tuyển dụng 1 câu'],
        goalEn: 'answer interview questions about themselves, their experience and motivation, then ask one question'),
    Scenario('🍽️', 'Gọi món ở nhà hàng', 'AI là phục vụ', AppColors.red,
        'At a restaurant. You are the waiter taking an order.',
        mission: ['Gọi 1 món chính và 1 đồ uống', 'Hỏi giá hoặc thành phần 1 món', 'Xin hóa đơn và thanh toán'],
        goalEn: 'order a main dish and a drink, ask about one dish, then ask for the bill'),
    Scenario('🏨', 'Nhận phòng khách sạn', 'AI là lễ tân', AppColors.orange,
        'At a hotel reception. You are the receptionist helping the guest check in.',
        mission: ['Nói tên và số đêm đã đặt', 'Hỏi giờ ăn sáng', 'Hỏi mật khẩu Wi-Fi'],
        goalEn: 'check in (name, number of nights), ask about breakfast time and the Wi-Fi'),
    Scenario('🗺️', 'Hỏi đường', 'Bạn là khách du lịch', AppColors.teal,
        'On the street. The learner is a tourist asking for directions; you are a local.',
        mission: ['Hỏi đường tới ga tàu hoặc bảo tàng', 'Hỏi đi bộ mất bao lâu', 'Nhắc lại đường đi để kiểm tra', 'Cảm ơn'],
        goalEn: 'ask how to get to a place, ask how long it takes, repeat the directions, and say thanks'),
    Scenario('📅', 'Họp nhóm', 'AI là trưởng nhóm', Color(0xFF5F3DC4),
        'A short team meeting about the schedule of a project. You are the team leader.',
        mission: ['Báo cáo việc bạn đã làm', 'Nói 1 khó khăn', 'Đề xuất hạn chót mới'],
        goalEn: 'report their progress, describe one problem and suggest a new deadline'),
    Scenario('🛍️', 'Mua sắm', 'AI là nhân viên bán hàng', AppColors.pink,
        'In a clothes shop. You are the shop assistant.',
        mission: ['Hỏi có cỡ / màu khác không', 'Xin thử đồ', 'Hỏi giá và trả giá nhẹ'],
        goalEn: 'ask for another size or color, ask to try it on, ask the price'),
    Scenario('☕', 'Nói chuyện tự do', 'Chuyện hằng ngày', AppColors.green,
        'A casual chat between friends about daily life, weekend and hobbies.',
        mission: ['Kể về cuối tuần của bạn', 'Nói 1 sở thích', 'Hỏi bạn kia 2 câu'],
        goalEn: 'talk about their weekend and a hobby, and ask the friend two questions'),
    Scenario('🏥', 'Đi khám bệnh', 'AI là bác sĩ', AppColors.red,
        "At a clinic. You are a kind doctor asking about the patient's symptoms.",
        mission: ['Nói bạn bị đau ở đâu', 'Nói bị từ khi nào', 'Hỏi cách uống thuốc'],
        goalEn: 'describe their symptoms and since when, then ask how to take the medicine'),
    Scenario('✈️', 'Làm thủ tục sân bay', 'AI là nhân viên check-in', AppColors.blue,
        'At an airport check-in counter. You are the airline staff.',
        mission: ['Đưa hộ chiếu, nói điểm đến', 'Hỏi gửi hành lý được bao nhiêu kg', 'Xin ghế cạnh cửa sổ', 'Hỏi cổng và giờ lên máy bay'],
        goalEn: 'check in for a flight, ask about the baggage limit, ask for a window seat, and ask for the gate and boarding time'),
    Scenario('📞', 'Gọi điện đặt lịch hẹn', 'AI là lễ tân phòng khám', AppColors.teal,
        'A phone call to a dental clinic. You are the receptionist; the learner wants to book an appointment.',
        mission: ['Nói muốn đặt lịch hẹn', 'Chọn ngày giờ phù hợp', 'Đánh vần tên của bạn', 'Xác nhận lại lịch'],
        goalEn: 'book an appointment by phone, agree on a day and time, spell their name and confirm'),
    Scenario('😤', 'Phàn nàn lịch sự', 'AI là quản lý khách sạn', AppColors.orange,
        'At a hotel. The learner has a problem with the room (air conditioner broken, noisy). You are the manager.',
        mission: ['Nói rõ vấn đề của phòng', 'Yêu cầu sửa hoặc đổi phòng', 'Giữ giọng lịch sự (could you / I would like)'],
        goalEn: 'politely complain about a room problem and ask for a fix or a room change'),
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
          Card(
            key: const Key('talk-shadowing'),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: const IconBubble(emoji: '🦜', color: AppColors.teal),
              title: const Text('Shadowing: nghe và nói theo', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('AI chấm độ chính xác, ngữ điệu, tốc độ'),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.teal),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const ShadowingScreen())),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 0, 8),
            child: Text('🎭  Đóng vai tình huống',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          for (final (i, sc) in ScenariosScreen.scenarios.indexed)
            Card(
              key: Key('scenario-$i'),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: IconBubble(emoji: sc.emoji, color: sc.color),
                title: Text(sc.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(sc.mission.isEmpty
                    ? sc.subtitle
                    : '${sc.subtitle} · ${sc.mission.length} nhiệm vụ'),
                trailing: Icon(Icons.chevron_right_rounded, color: sc.color),
                onTap: () => _open(sc),
              ),
            ),
        ],
      ),
    );
  }
}
