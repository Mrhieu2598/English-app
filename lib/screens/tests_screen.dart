import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../services/level.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'essay_screen.dart';
import 'listening_test_screen.dart';
import 'mistakes_screen.dart';
import 'toeic_mini_screen.dart';
import 'passage_screen.dart';
import 'writing_test_screen.dart';

class TestsScreen extends StatelessWidget {
  const TestsScreen({super.key});

  static const minWords = 4;

  Future<void> _open(BuildContext context, bool listening) async {
    final words = await AppDb.instance.learnedWords();
    if (!context.mounted) return;
    if (words.length < minWords) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Học ít nhất $minWords từ rồi mới làm test được nhé '
            '(bạn đang có ${words.length} từ).',
          ),
        ),
      );
      return;
    }
    words.shuffle();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => listening
            ? ListeningTestScreen(pool: words)
            : WritingTestScreen(pool: words),
      ),
    );
  }

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Settings.instance.levelVersion,
        builder: (context, _, _) => _build(context),
      );

  Widget _build(BuildContext context) {
    final level = Level.current;
    return Scaffold(
      appBar: AppBar(title: const Text('Bài test')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text(
            'Bài đoạn văn do AI soạn theo trình độ ${level.cefr} của bạn, mỗi lần một bài mới.',
            style: const TextStyle(color: Colors.black54, fontSize: 15),
          ),
          const _SectionTitle('🏆', 'Luyện đề'),
          _TestCard(
            key: const Key('test-toeic'),
            gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), AppColors.violet]),
            emoji: '📝',
            title: 'TOEIC mini hôm nay',
            lines: const ['10 câu đủ Part 1 đến Part 7', 'Chấm ngay, có giải thích tiếng Việt'],
            onTap: () => _push(context, const ToeicMiniScreen()),
          ),
          const SizedBox(height: 12),
          _TestCard(
            key: const Key('test-mistakes'),
            gradient: const LinearGradient(colors: [AppColors.red, AppColors.orange]),
            emoji: '🩹',
            title: 'Sổ lỗi sai',
            lines: const ['Ôn lại từ và câu bạn từng làm sai'],
            onTap: () => _push(context, const MistakesScreen()),
          ),
          const _SectionTitle('🎧', 'Listening'),
          _TestCard(
            key: const Key('test-listening'),
            gradient: const LinearGradient(
              colors: [AppColors.blue, AppColors.teal],
            ),
            emoji: '🔤',
            title: 'Nghe từ',
            lines: const [
              'Nghe rồi gõ lại từ hoặc chọn nghĩa',
              '10 câu · từ đã học',
            ],
            onTap: () => _open(context, true),
          ),
          const SizedBox(height: 12),
          _TestCard(
            key: const Key('test-listen-passage'),
            gradient: const LinearGradient(
              colors: [Color(0xFF3B82F6), AppColors.violet],
            ),
            emoji: '📻',
            title: 'Nghe đoạn văn',
            lines: [
              'Nghe cả bài nói ${level.passageWords.$1}-${level.passageWords.$2} từ',
              '${level.questionCount} câu hỏi kiểu TOEIC Part 4',
            ],
            onTap: () => _push(context, const PassageScreen(kind: 'listening')),
          ),
          const _SectionTitle('📖', 'Reading'),
          _TestCard(
            key: const Key('test-reading'),
            gradient: const LinearGradient(
              colors: [AppColors.green, AppColors.teal],
            ),
            emoji: '📰',
            title: 'Đọc đoạn văn',
            lines: [
              'Email, thông báo, bài báo ${level.passageWords.$1}-${level.passageWords.$2} từ',
              '${level.questionCount} câu hỏi kiểu TOEIC Part 7 · có bản dịch',
            ],
            onTap: () => _push(context, const PassageScreen(kind: 'reading')),
          ),
          const _SectionTitle('✍️', 'Writing'),
          _TestCard(
            key: const Key('test-writing'),
            gradient: const LinearGradient(
              colors: [AppColors.orange, AppColors.pink],
            ),
            emoji: '✏️',
            title: 'Viết câu',
            lines: const [
              'Điền từ, dịch từ, viết 2-3 câu',
              '9 câu · từ đã học',
            ],
            onTap: () => _open(context, false),
          ),
          const SizedBox(height: 12),
          _TestCard(
            key: const Key('test-essay'),
            gradient: const LinearGradient(
              colors: [AppColors.pink, AppColors.violet],
            ),
            emoji: '📝',
            title: 'Viết đoạn văn',
            lines: [
              'Viết email / nêu ý kiến ${level.essayWords.$1}-${level.essayWords.$2} từ',
              'AI chấm điểm, sửa từng lỗi, có bài mẫu',
            ],
            onTap: () => _push(context, const EssayScreen()),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String emoji, title;
  const _SectionTitle(this.emoji, this.title);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 0, 10),
    child: Text(
      '$emoji  $title',
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
    ),
  );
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
    padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
    child: Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 40)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              for (final l in lines)
                Text(
                  l,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 30),
      ],
    ),
  );
}
