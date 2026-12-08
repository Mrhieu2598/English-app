import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../theme.dart';
import 'listening_test_screen.dart';
import 'writing_test_screen.dart';

class TestsScreen extends StatelessWidget {
  const TestsScreen({super.key});

  static const minWords = 4;

  Future<void> _open(BuildContext context, bool listening) async {
    final words = await AppDb.instance.learnedWords();
    if (!context.mounted) return;
    if (words.length < minWords) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Học ít nhất $minWords từ rồi mới làm test được nhé '
              '(bạn đang có ${words.length} từ).')));
      return;
    }
    words.shuffle();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => listening
          ? ListeningTestScreen(pool: words)
          : WritingTestScreen(pool: words),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bài test')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text(
              'Câu hỏi chỉ lấy từ những từ bạn đã học. Câu sai sẽ được đưa vào ôn tập.',
              style: TextStyle(color: Colors.black54, fontSize: 15),
            ),
          ),
          _TestCard(
            key: const Key('test-listening'),
            gradient: const LinearGradient(colors: [AppColors.blue, AppColors.teal]),
            emoji: '🎧',
            title: 'Listening',
            lines: const ['Nghe rồi gõ lại từ', 'Nghe rồi chọn nghĩa đúng', '10 câu · chấm ngay'],
            onTap: () => _open(context, true),
          ),
          const SizedBox(height: 16),
          _TestCard(
            key: const Key('test-writing'),
            gradient: const LinearGradient(colors: [AppColors.orange, AppColors.pink]),
            emoji: '✍️',
            title: 'Writing',
            lines: const ['Điền từ vào câu, dịch từ', 'Viết 2-3 câu cho AI chấm', '9 câu'],
            onTap: () => _open(context, false),
          ),
        ],
      ),
    );
  }
}

class _TestCard extends StatelessWidget {
  final Gradient gradient;
  final String emoji, title;
  final List<String> lines;
  final VoidCallback onTap;
  const _TestCard({
    super.key,
    required this.gradient,
    required this.emoji,
    required this.title,
    required this.lines,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GradientCard(
        gradient: gradient,
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('• $l',
                          style: const TextStyle(color: Colors.white, fontSize: 15)),
                    ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('Bắt đầu',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: (gradient as LinearGradient).colors.first)),
                  ),
                ],
              ),
            ),
            Text(emoji, style: const TextStyle(fontSize: 64)),
          ],
        ),
      );
}
