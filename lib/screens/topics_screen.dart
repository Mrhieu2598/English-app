import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import '../theme.dart';
import 'learn_screen.dart';

class TopicsScreen extends StatefulWidget {
  const TopicsScreen({super.key});
  @override
  State<TopicsScreen> createState() => TopicsScreenState();
}

class TopicsScreenState extends State<TopicsScreen> {
  List<String> _topics = [];
  Map<String, (int, int)> _progress = {};

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final t = await AppDb.instance.topics();
    final p = await AppDb.instance.topicProgress();
    if (!mounted) return;
    setState(() {
      _topics = t;
      _progress = p;
    });
  }

  Future<void> _open(String topic) async {
    final words = await AppDb.instance.wordsInTopic(topic);
    if (!mounted) return;
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LearnScreen(title: topic, words: words)));
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chủ đề từ vựng')),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            mainAxisExtent: 200, // chiều cao cố định, không phụ thuộc bề ngang
          ),
          itemCount: _topics.length,
          itemBuilder: (_, i) {
            final t = _topics[i];
            final style = TopicStyle.of(t);
            final (learned, total) = _progress[t] ?? (0, 10);
            return GradientCard(
              key: Key('topic-$i'),
              gradient: style.gradient,
              padding: const EdgeInsets.all(16),
              onTap: () => _open(t),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(style.emoji, style: const TextStyle(fontSize: 28)),
                  ),
                  const Spacer(),
                  Text(t,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('$learned/$total từ',
                      style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : learned / total,
                      minHeight: 6,
                      color: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
