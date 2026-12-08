import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/media_service.dart';
import '../services/speech_service.dart';

/// Hội thoại: nói (hoặc gõ) -> Gemini trả lời -> app đọc to câu trả lời.
class ChatScreen extends StatefulWidget {
  final String title;
  final String scenario;
  const ChatScreen({super.key, required this.title, required this.scenario});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messages = <ChatMessage>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _thinking = false;
  bool _listening = false;
  bool _showCorrections = true;
  List<String> _learned = [];
  static final _opener = ChatMessage('user', 'Hi! Please start the conversation.');

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    MediaService.instance.stop();
    SpeechService.instance.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    _learned = (await AppDb.instance.learnedWords()).map((w) => w.word).toList();
    // AI mở lời trước.
    await _ask(_opener, hidden: true);
  }

  Future<void> _ask(ChatMessage userMsg, {bool hidden = false}) async {
    setState(() {
      if (!hidden) _messages.add(userMsg);
      _thinking = true;
    });
    _scrollDown();
    try {
      // Gemini cần lượt đầu tiên là của người dùng -> luôn mở đầu bằng câu chào.
      final history = [_opener, ..._messages];
      final reply = await GeminiService.instance.chat(
        scenario: widget.scenario,
        history: history,
        learnedWords: _learned,
      );
      // Ghi chú sửa lỗi thuộc về câu của người học -> gắn vào tin nhắn đó.
      if (!hidden && reply.correction != null) {
        final i = _messages.length - 1;
        _messages[i] = ChatMessage('user', _messages[i].text, reply.correction);
      }
      final aiMsg = ChatMessage('ai', reply.text);
      setState(() => _messages.add(aiMsg));
      if (!hidden) await AppDb.instance.saveChat(widget.title, _messages[_messages.length - 2]);
      await AppDb.instance.saveChat(widget.title, aiMsg);
      _scrollDown();
      await MediaService.instance.speak(reply.text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty || _thinking) return;
    _input.clear();
    _ask(ChatMessage('user', text));
  }

  Future<void> _mic() async {
    if (_listening) {
      await SpeechService.instance.stop();
      setState(() => _listening = false);
      return;
    }
    await MediaService.instance.stop();
    setState(() => _listening = true);
    final ok = await SpeechService.instance.listen(onText: (text, isFinal) {
      if (!mounted) return;
      setState(() {
        _input.text = text; // hiện ra để sửa trước khi gửi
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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Ẩn/hiện ghi chú sửa lỗi',
            icon: Icon(_showCorrections ? Icons.spellcheck : Icons.visibility_off),
            onPressed: () => setState(() => _showCorrections = !_showCorrections),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length,
              itemBuilder: (_, i) {
                final m = _messages[i];
                final mine = m.role == 'user';
                return Align(
                  alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.8),
                    decoration: BoxDecoration(
                      color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: Text(m.text, style: const TextStyle(fontSize: 16))),
                            if (!mine)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.volume_up, size: 20),
                                onPressed: () => MediaService.instance.speak(m.text),
                              ),
                          ],
                        ),
                        if (mine && _showCorrections && m.correction != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('✏️ ${m.correction}',
                                style: TextStyle(color: scheme.error, fontSize: 13)),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_thinking) const LinearProgressIndicator(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  IconButton.filled(
                    iconSize: 28,
                    icon: Icon(_listening ? Icons.stop : Icons.mic),
                    onPressed: _thinking ? null : _mic,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Bấm micro để nói, hoặc gõ ở đây',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.send), onPressed: _send),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
