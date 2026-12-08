import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/level.dart';
import '../services/live_service.dart';
import '../services/media_service.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'scenarios_screen.dart';

/// Nói chuyện live, rảnh tay với AI (Gemini Live API).
class LiveChatScreen extends StatefulWidget {
  final Scenario scenario;
  const LiveChatScreen({super.key, required this.scenario});

  @override
  State<LiveChatScreen> createState() => _LiveChatScreenState();
}

class _LiveChatScreenState extends State<LiveChatScreen> {
  final _messages = <ChatMessage>[];
  final _scroll = ScrollController();
  LiveSession? _session;
  StreamSubscription<LiveText>? _sub;
  LiveState _state = LiveState.idle;
  bool _reviewing = false;

  @override
  void initState() {
    super.initState();
    MediaService.instance.stop();
    _start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _session?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<String> _prompt() async {
    final learned = (await AppDb.instance.learnedWords())
        .map((w) => w.word)
        .take(40);
    return '''
You are a friendly English speaking partner for ${Level.current.aiDescription}.
Role-play this situation: ${widget.scenario.prompt}
Speak slowly and clearly, in short simple sentences (max 2 sentences per turn),
then ask one question to keep the conversation going. Start by greeting the learner.
When natural, reuse some words the learner studied: ${learned.join(', ')}.
If the learner makes a clear mistake, first answer naturally, then add one short
correction like "By the way, you can say: ...". If the learner is stuck or speaks
Vietnamese, help with one simple English sentence they can repeat.
Always speak English (never Vietnamese).''';
  }

  Future<void> _start() async {
    await _sub?.cancel();
    await _session?.dispose();
    final s = LiveSession.create()
      ..allowInterrupt = Settings.instance.liveAllowInterrupt;
    _session = s;
    s.state.addListener(() {
      if (mounted) setState(() => _state = s.state.value);
    });
    _sub = s.texts.listen(_onText);
    setState(() => _state = LiveState.connecting);
    await s.start(systemPrompt: await _prompt());
  }

  void _onText(LiveText t) {
    if (!mounted) return;
    setState(() {
      if (t.append && _messages.isNotEmpty && _messages.last.role == t.role) {
        final last = _messages.removeLast();
        _messages.add(ChatMessage(t.role, '${last.text}${t.text}'));
      } else {
        _messages.add(ChatMessage(t.role, t.text.trimLeft()));
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _end() async {
    await _session?.stop();
    for (final m in _messages) {
      AppDb.instance.saveChat(widget.scenario.name, m);
    }
    if (!mounted) return;
    if (_messages.where((m) => m.role == 'user').isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _reviewing = true);
    try {
      final r = await GeminiService.instance.reviewConversation(_messages);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ReviewSheet(review: r),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sc = widget.scenario;
    final active =
        _state == LiveState.listening ||
        _state == LiveState.aiSpeaking ||
        _state == LiveState.connecting;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            IconBubble(emoji: sc.emoji, color: sc.color, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                sc.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.red.withValues(alpha: active ? 1 : 0.3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'LIVE',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Cứ nói tự nhiên như gọi điện. Lời của bạn và của AI sẽ hiện ở đây.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.black.withValues(alpha: 0.5),
                          fontSize: 15,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => ChatBubble(
                      message: _messages[i],
                      color: sc.color,
                      showCorrection: false,
                    ),
                  ),
          ),
          _ControlPanel(
            state: _state,
            error: _session?.error,
            reviewing: _reviewing,
            allowInterrupt: Settings.instance.liveAllowInterrupt,
            onInterruptChanged: (v) async {
              await Settings.instance.setLiveAllowInterrupt(v);
              _session?.allowInterrupt = v;
              setState(() {});
            },
            onStart: _start,
            onEnd: _end,
          ),
        ],
      ),
    );
  }
}

class _ControlPanel extends StatelessWidget {
  final LiveState state;
  final String? error;
  final bool reviewing;
  final bool allowInterrupt;
  final ValueChanged<bool> onInterruptChanged;
  final VoidCallback onStart;
  final VoidCallback onEnd;
  const _ControlPanel({
    required this.state,
    required this.error,
    required this.reviewing,
    required this.allowInterrupt,
    required this.onInterruptChanged,
    required this.onStart,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon, String label) = switch (state) {
      LiveState.connecting => (
        AppColors.blue,
        Icons.sync_rounded,
        'Đang kết nối…',
      ),
      LiveState.listening => (
        AppColors.orange,
        Icons.mic_rounded,
        'Mời bạn nói…',
      ),
      LiveState.aiSpeaking => (
        AppColors.violet,
        Icons.graphic_eq_rounded,
        'AI đang nói…',
      ),
      LiveState.error => (AppColors.red, Icons.error_outline_rounded, 'Có lỗi'),
      _ => (Colors.black38, Icons.mic_off_rounded, 'Đã kết thúc'),
    };
    final running =
        state == LiveState.listening ||
        state == LiveState.aiSpeaking ||
        state == LiveState.connecting;
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: const Color(0x33000000),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PulseOrb(color: color, icon: icon, pulsing: running),
              const SizedBox(height: 10),
              Text(
                label,
                key: const Key('live-status'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              if (state == LiveState.error && error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    error!,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 12),
              if (reviewing)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('AI đang xem lại buổi nói để nhận xét…'),
                )
              else if (running)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('live-end'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.red,
                    ),
                    onPressed: onEnd,
                    icon: const Icon(Icons.call_end_rounded),
                    label: const Text('Kết thúc và xem nhận xét'),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('live-start'),
                    onPressed: onStart,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Bắt đầu nói'),
                  ),
                ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Cho phép nói chen ngang (nên dùng tai nghe)',
                ),
                value: allowInterrupt,
                onChanged: onInterruptChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulseOrb extends StatefulWidget {
  final Color color;
  final IconData icon;
  final bool pulsing;
  const _PulseOrb({
    required this.color,
    required this.icon,
    required this.pulsing,
  });

  @override
  State<_PulseOrb> createState() => _PulseOrbState();
}

class _PulseOrbState extends State<_PulseOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.pulsing) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_PulseOrb old) {
    super.didUpdateWidget(old);
    if (widget.pulsing && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.pulsing && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) => Container(
      width: 92,
      height: 92,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: widget.color.withValues(alpha: 0.12 + 0.12 * _c.value),
      ),
      child: Container(
        width: 64 + 6 * _c.value,
        height: 64 + 6 * _c.value,
        decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
        child: Icon(widget.icon, color: Colors.white, size: 32),
      ),
    ),
  );
}

class _ReviewSheet extends StatelessWidget {
  final Map<String, dynamic> review;
  const _ReviewSheet({required this.review});

  @override
  Widget build(BuildContext context) {
    final items = (review['items'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Text(
            '📝 Nhận xét buổi nói',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            '${review['summary'] ?? ''}',
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const ResultBanner(
              ok: true,
              text: 'Không có lỗi đáng kể. Giỏi lắm!',
            ),
          for (final it in items)
            Card(
              color: AppColors.background,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '❌ ${it['said']}',
                      style: const TextStyle(
                        color: AppColors.red,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '✅ ${it['better']}',
                            style: const TextStyle(
                              color: AppColors.green,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          color: AppColors.violet,
                          icon: const Icon(Icons.volume_up_rounded),
                          onPressed: () =>
                              MediaService.instance.speak('${it['better']}'),
                        ),
                      ],
                    ),
                    Text(
                      '${it['why']}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
