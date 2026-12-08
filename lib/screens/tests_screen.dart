import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import 'listening_test_screen.dart';
import 'writing_test_screen.dart';

class TestsScreen extends StatelessWidget {
  const TestsScreen({super.key});

  static const minWords = 4;

  Future<void> _open(BuildContext context, bool listening) async {
    final words = await AppDb.instance.learnedWords();
    if (!context.mounted) return;
    if (words.length < minWords) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Học ít nhất $minWords từ rồi mới làm test được nhé.')));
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
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Câu hỏi chỉ lấy từ những từ bạn đã học. Câu sai sẽ được đưa vào ôn tập.'),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.headphones, size: 36),
              title: const Text('Listening'),
              subtitle: const Text('Nghe rồi gõ lại từ, hoặc chọn nghĩa đúng. 10 câu.'),
              onTap: () => _open(context, true),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.edit_note, size: 36),
              title: const Text('Writing'),
              subtitle: const Text('Điền từ, dịch từ, và viết 2-3 câu cho AI chấm.'),
              onTap: () => _open(context, false),
            ),
          ),
        ],
      ),
    );
  }
}
