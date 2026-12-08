import 'package:material_ui/material_ui.dart';

import '../services/db.dart';
import 'learn_screen.dart';

class TopicsScreen extends StatefulWidget {
  const TopicsScreen({super.key});
  @override
  State<TopicsScreen> createState() => _TopicsScreenState();
}

class _TopicsScreenState extends State<TopicsScreen> {
  List<String> _topics = [];
  Map<String, int> _progress = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await AppDb.instance.topics();
    final p = await AppDb.instance.topicProgress();
    if (!mounted) return;
    setState(() {
      _topics = t;
      _progress = p;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chủ đề từ vựng')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView.builder(
          itemCount: _topics.length,
          itemBuilder: (_, i) {
            final t = _topics[i];
            final pct = _progress[t] ?? 0;
            return ListTile(
              title: Text(t),
              subtitle: LinearProgressIndicator(value: pct / 100),
              trailing: Text('$pct%'),
              onTap: () async {
                final words = await AppDb.instance.wordsInTopic(t);
                if (!context.mounted) return;
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => LearnScreen(title: t, words: words)));
                _load();
              },
            );
          },
        ),
      ),
    );
  }
}
