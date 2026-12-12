import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/media_service.dart';
import '../services/speech_service.dart';
import '../theme.dart';
import 'review_sheet.dart';
import 'scenarios_screen.dart';

/// Hội thoại: nói (hoặc gõ) -> Gemini trả lời -> app đọc to câu trả lời.
class ChatScreen extends StatefulWidget {
  final Scenario scenario;
  const ChatScreen({super.key, required this.scenario});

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
  bool _counted = false;
  bool _reviewing = false;
  String? _error;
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
    await _ask(null); // AI mở lời trước
  }

  /// Gửi [userMsg] (null = để AI mở lời) và nhận câu trả lời.
  Future<void> _ask(ChatMessage? userMsg) async {
    setState(() {
      if (userMsg != null) _messages.add(userMsg);
      _thinking = true;
      _error = null;
    });
    _scrollDown();
    try {
      // Gemini cần lượt đầu tiên là của người dùng -> luôn mở đầu bằng câu chào.
      final reply = await GeminiService.instance.chat(
        scenario: widget.scenario.fullPrompt,
        history: [_opener, ..._messages],
        learnedWords: _learned,
      );
      if (!mounted) return;
      // Ghi chú sửa lỗi thuộc về câu của người học -> gắn vào tin nhắn đó.
      if (userMsg != null) {
        final i = _messages.length - 1;
        _messages[i] = ChatMessage('user', userMsg.text, reply.correction);
        AppDb.instance.saveChat(widget.scenario.name, _messages[i]);
        if (reply.correction != null) {
          AppDb.instance.addSentenceMistake(userMsg.text, reply.correction!, 'chat');
        }
        if (!_counted) {
          _counted = true;
          AppDb.instance.bumpStat('speaking');
        }
      }
      final aiMsg = ChatMessage('ai', reply.text);
      setState(() => _messages.add(aiMsg));
      AppDb.instance.saveChat(widget.scenario.name, aiMsg);
      _scrollDown();
      MediaService.instance.speak(reply.text); // không chờ đọc xong
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  Future<void> _end() async {
    if (_messages.where((m) => m.role == 'user').isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _reviewing = true);
    await reviewConversationAndShow(context, messages: _messages,
        scenario: widget.scenario,
        onReviewed: () {
          if (mounted) setState(() => _reviewing = false);
        });
    if (mounted) setState(() => _reviewing = false);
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

  void _retry() {
    // Gửi lại câu cuối cùng của người học (hoặc để AI mở lời lại).
    if (_messages.isNotEmpty && _messages.last.role == 'user') {
      final last = _messages.removeLast();
      _ask(last);
    } else {
      _ask(null);
    }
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
    final sc = widget.scenario;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            IconBubble(emoji: sc.emoji, color: sc.color, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Text(sc.name,
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ẩn/hiện ghi chú sửa lỗi',
            color: _showCorrections ? AppColors.orange : Colors.black38,
            icon: const Icon(Icons.spellcheck_rounded),
            onPressed: () => setState(() => _showCorrections = !_showCorrections),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _reviewing
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : TextButton(
                    key: const Key('chat-end'),
                    onPressed: _thinking ? null : _end,
                    child: const Text('Kết thúc'),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(14),
              itemCount: _messages.length + 1 + (_thinking || _error != null ? 1 : 0),
              itemBuilder: (_, j) {
                if (j == 0) return MissionCard(scenario: sc);
                final i = j - 1;
                if (i == _messages.length) {
                  return _error != null
                      ? _ErrorBubble(error: _error!, onRetry: _retry)
                      : const _TypingBubble();
                }
                return ChatBubble(
                  message: _messages[i],
                  color: sc.color,
                  showCorrection: _showCorrections,
                );
              },
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12)],
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                child: Row(
                  children: [
                    IconButton.filled(
                      key: const Key('chat-mic'),
                      style: IconButton.styleFrom(
                        backgroundColor: _listening ? AppColors.red : AppColors.orange,
                        padding: const EdgeInsets.all(14),
                      ),
                      iconSize: 26,
                      icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded),
                      onPressed: _mic,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('chat-input'),
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: _listening ? 'Đang nghe...' : 'Bấm micro để nói, hoặc gõ',
                          fillColor: AppColors.background,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      key: const Key('chat-send'),
                      color: AppColors.violet,
                      icon: const Icon(Icons.send_rounded),
                      onPressed: _thinking ? null : _send,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final Color color;
  final bool showCorrection;
  const ChatBubble({super.key, required this.message, required this.color, required this.showCorrection});

  @override
  Widget build(BuildContext context) {
    final mine = message.role == 'user';
    final maxW = MediaQuery.of(context).size.width * 0.8;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            constraints: BoxConstraints(maxWidth: maxW),
            decoration: BoxDecoration(
              gradient: mine ? AppColors.heroGradient : null,
              color: mine ? null : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(mine ? 20 : 6),
                bottomRight: Radius.circular(mine ? 6 : 20),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(message.text,
                        style: TextStyle(
                            fontSize: 16, color: mine ? Colors.white : AppColors.ink)),
                  ),
                ),
                if (!mine)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    color: color,
                    icon: const Icon(Icons.volume_up_rounded, size: 20),
                    onPressed: () => MediaService.instance.speak(message.text),
                  ),
              ],
            ),
          ),
          if (mine && showCorrection && message.correction != null)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(10),
              constraints: BoxConstraints(maxWidth: maxW),
              decoration: BoxDecoration(
                color: AppColors.yellow.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text('✏️ ${message.correction}', style: const TextStyle(fontSize: 14)),
            ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 10),
              Text('AI đang trả lời…', style: TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      );
}

class _ErrorBubble extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorBubble({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.red.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.red),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(error, maxLines: 6, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.red),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      );
}
