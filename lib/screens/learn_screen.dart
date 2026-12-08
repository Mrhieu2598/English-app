import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/media_service.dart';
import '../services/speech_service.dart';

/// Lật lần lượt từng thẻ từ. Bấm "Nhớ rồi" / "Chưa nhớ" để ghi kết quả.
class LearnScreen extends StatefulWidget {
  final String title;
  final List<Word> words;
  const LearnScreen({super.key, required this.title, required this.words});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  int _i = 0;
  bool _showMeaning = false;
  String? _heard;
  bool _listening = false;

  Word get _w => widget.words[_i];

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void dispose() {
    MediaService.instance.stop();
    super.dispose();
  }

  Future<void> _prepare() async {
    if (widget.words.isEmpty) return;
    await MediaService.instance.ensureMedia(_w);
    if (!mounted) return;
    setState(() {});
    MediaService.instance.playWord(_w);
  }

  Future<void> _answer(bool remembered) async {
    await AppDb.instance.recordAnswer(_w, remembered);
    if (_i + 1 >= widget.words.length) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Xong rồi! 🎉'),
          content: Text('Bạn đã đi hết ${widget.words.length} từ.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK')),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() {
      _i++;
      _showMeaning = false;
      _heard = null;
    });
    _prepare();
  }

  Future<void> _tryPronounce() async {
    setState(() {
      _listening = true;
      _heard = null;
    });
    final ok = await SpeechService.instance.listen(onText: (text, isFinal) {
      if (!mounted) return;
      setState(() {
        _heard = text;
        if (isFinal) _listening = false;
      });
    });
    if (!ok && mounted) {
      setState(() => _listening = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Không bật được micro. Kiểm tra quyền micro của app.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(child: Text('Không có từ nào ở đây.')),
      );
    }
    final w = _w;
    final theme = Theme.of(context);
    final heardOk = _heard != null &&
        _heard!.toLowerCase().contains(w.word.toLowerCase().replaceAll('-', ' '));
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · ${_i + 1}/${widget.words.length}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SizedBox(
            height: 180,
            child: Center(
              child: (w.imageUrl != null && w.imageUrl!.isNotEmpty)
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(w.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) =>
                              Text(w.emoji, style: const TextStyle(fontSize: 96))),
                    )
                  : Text(w.emoji, style: const TextStyle(fontSize: 96)),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(w.word, style: theme.textTheme.displaySmall),
              IconButton(
                iconSize: 36,
                icon: const Icon(Icons.volume_up),
                onPressed: () => MediaService.instance.playWord(w),
              ),
            ],
          ),
          Text('${w.ipa ?? ''}  (${w.pos})',
              textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
          const SizedBox(height: 16),
          if (_showMeaning) ...[
            Text(w.meaningVi,
                textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            ListTile(
              title: Text(w.exampleEn),
              subtitle: Text(w.exampleVi),
              trailing: IconButton(
                icon: const Icon(Icons.volume_up_outlined),
                onPressed: () => MediaService.instance.speak(w.exampleEn),
              ),
            ),
          ] else
            OutlinedButton(
              onPressed: () => setState(() => _showMeaning = true),
              child: const Text('Xem nghĩa'),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: Icon(_listening ? Icons.mic : Icons.mic_none),
            label: Text(_listening ? 'Đang nghe...' : 'Đọc thử'),
            onPressed: _listening ? null : _tryPronounce,
          ),
          if (_heard != null && _heard!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                heardOk ? '✅ Chuẩn! App nghe được: "$_heard"' : '❌ App nghe thành: "$_heard". Nghe lại và thử lần nữa.',
                textAlign: TextAlign.center,
              ),
            ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _answer(false),
                  child: const Text('Chưa nhớ'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => _answer(true),
                  child: const Text('Nhớ rồi'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
