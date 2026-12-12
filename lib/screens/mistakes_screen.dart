import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/media_service.dart';
import '../theme.dart';

/// Sổ lỗi sai: gom các từ và câu làm sai ở bài test, game, nói với AI,
/// đóng vai và TOEIC mini. Ôn đúng 2 lần liền thì lỗi được đánh dấu đã sửa.
class MistakesScreen extends StatefulWidget {
  const MistakesScreen({super.key});
  @override
  State<MistakesScreen> createState() => _MistakesScreenState();
}

class _MistakesScreenState extends State<MistakesScreen> {
  List<Mistake> _words = [], _sentences = [], _fixed = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = AppDb.instance;
    final w = await db.mistakes(kind: 'word');
    final s = await db.mistakes(kind: 'sentence');
    final f = await db.mistakes(resolved: true);
    if (!mounted) return;
    setState(() {
      _words = w;
      _sentences = s;
      _fixed = f;
      _loaded = true;
    });
  }

  Future<void> _practice() async {
    final all = [..._words, ..._sentences]..shuffle();
    if (all.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MistakePracticeScreen(items: all.take(15).toList()),
    ));
    _load();
  }

  Future<void> _delete(Mistake m) async {
    await AppDb.instance.deleteMistake(m.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final open = _words.length + _sentences.length;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sổ lỗi sai'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Từ (${_words.length})'),
              Tab(text: 'Câu (${_sentences.length})'),
              Tab(text: 'Đã sửa (${_fixed.length})'),
            ],
          ),
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: GradientCard(
                      key: const Key('mistakes-practice'),
                      gradient: const LinearGradient(colors: [AppColors.red, AppColors.orange]),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: open == 0 ? null : _practice,
                      child: Row(
                        children: [
                          const Text('🩹', style: TextStyle(fontSize: 34)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(open == 0 ? 'Chưa có lỗi nào cần sửa' : 'Ôn lỗi sai ($open)',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                                const Text('Đúng 2 lần liền thì lỗi được đánh dấu đã sửa',
                                    style: TextStyle(color: Colors.white)),
                              ],
                            ),
                          ),
                          if (open > 0) const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _list(_words, 'Làm sai từ nào ở bài test hay trò chơi, từ đó sẽ hiện ở đây.'),
                        _list(_sentences,
                            'Câu bạn nói hoặc viết sai (khi nói với AI, đóng vai, làm bài) và câu TOEIC mini làm sai sẽ hiện ở đây.'),
                        _list(_fixed, 'Lỗi đã sửa xong sẽ hiện ở đây.'),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _list(List<Mistake> items, String empty) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(empty, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final m = items[i];
        return Dismissible(
          key: ValueKey('m-${m.id}'),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            color: AppColors.red.withValues(alpha: 0.15),
            child: const Icon(Icons.delete_rounded, color: AppColors.red),
          ),
          onDismissed: (_) => _delete(m),
          child: Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              leading: m.isWord
                  ? Text(m.emoji ?? '📕', style: const TextStyle(fontSize: 30))
                  : const Text('✏️', style: TextStyle(fontSize: 26)),
              title: Text(m.isWord ? m.wrong : '❌ ${m.wrong}',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: m.isWord ? AppColors.ink : AppColors.red)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.isWord ? m.fix : '✅ ${m.fix}',
                      style: TextStyle(color: m.isWord ? Colors.black87 : AppColors.green)),
                  if ((m.note ?? '').isNotEmpty)
                    Text(m.note!, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                  Text('${m.sourceName} · sai ${m.times} lần',
                      style: const TextStyle(color: Colors.black38, fontSize: 12)),
                ],
              ),
              trailing: IconButton(
                color: AppColors.violet,
                icon: const Icon(Icons.volume_up_rounded),
                onPressed: () => MediaService.instance.speak(m.isWord ? m.wrong : m.fix),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Ôn lại các lỗi: từ thì chọn nghĩa đúng, câu thì gõ lại / tự đánh giá.
class MistakePracticeScreen extends StatefulWidget {
  final List<Mistake> items;
  final Random? random;
  const MistakePracticeScreen({super.key, required this.items, this.random});
  @override
  State<MistakePracticeScreen> createState() => _MistakePracticeScreenState();
}

class _MistakePracticeScreenState extends State<MistakePracticeScreen> {
  late final Random _rnd = widget.random ?? Random();
  int _i = 0, _right = 0, _fixed = 0;
  List<String> _choices = [];
  List<String> _allMeanings = [];
  String? _picked;
  bool _revealed = false;
  bool? _autoOk;
  final _input = TextEditingController();

  Mistake get _m => widget.items[_i];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _input.dispose();
    MediaService.instance.stop();
    super.dispose();
  }

  Future<void> _init() async {
    _allMeanings = (await AppDb.instance.allWords()).map((w) => w.meaningVi).toSet().toList();
    _setup();
  }

  void _setup() {
    final m = _m;
    final others = _allMeanings.where((x) => x != m.fix).toList()..shuffle(_rnd);
    setState(() {
      _choices = m.isWord ? ([m.fix, ...others.take(3)]..shuffle(_rnd)) : [];
      _picked = null;
      _revealed = false;
      _autoOk = null;
      _input.clear();
    });
    if (m.isWord) MediaService.instance.speak(m.wrong);
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9' ]"), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<void> _result(bool ok) async {
    final done = await AppDb.instance.practiceMistake(_m, ok);
    if (ok) _right++;
    if (done) _fixed++;
  }

  Future<void> _pick(String c) async {
    if (_picked != null) return;
    final ok = c == _m.fix;
    setState(() => _picked = c);
    await _result(ok);
  }

  void _reveal() {
    final typed = _input.text.trim();
    setState(() {
      _revealed = true;
      _autoOk = typed.isEmpty ? null : _norm(typed) == _norm(_m.fix);
    });
    MediaService.instance.speak(_m.fix);
    if (_autoOk != null) _result(_autoOk!);
  }

  Future<void> _self(bool ok) async {
    await _result(ok);
    _next();
  }

  Future<void> _next() async {
    if (_i + 1 >= widget.items.length) {
      await showResultDialog(context,
          emoji: _fixed > 0 ? '🩹' : '💪',
          title: 'Xong lượt ôn lỗi!',
          message: 'Đúng $_right/${widget.items.length}. Sửa xong hẳn $_fixed lỗi.');
      if (mounted) Navigator.of(context).pop();
      return;
    }
    _i++;
    _setup();
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final answered = m.isWord ? _picked != null : (_revealed && _autoOk != null);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ôn lỗi sai'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_i + 1}/${widget.items.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text('${m.sourceName} · sai ${m.times} lần · đúng liền ${m.rightStreak}/${Mistake.toResolve}',
              style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 10),
          if (m.isWord) ..._wordBody(m) else ..._sentenceBody(m),
          if (answered) ...[
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('mistake-next'),
              onPressed: _next,
              child: Text(_i + 1 >= widget.items.length ? 'Xong' : 'Câu tiếp'),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _wordBody(Mistake m) => [
        GradientCard(
          gradient: const LinearGradient(colors: [AppColors.red, AppColors.orange]),
          child: Column(
            children: [
              Text(m.emoji ?? '📕', style: const TextStyle(fontSize: 48)),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(m.wrong,
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                  IconButton(
                    color: Colors.white,
                    icon: const Icon(Icons.volume_up_rounded),
                    onPressed: () => MediaService.instance.speak(m.wrong),
                  ),
                ],
              ),
              const Text('Nghĩa là gì?', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final (k, c) in _choices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              key: Key('mistake-choice-$k'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(14),
                backgroundColor: _picked == null
                    ? null
                    : c == m.fix
                        ? AppColors.green.withValues(alpha: 0.15)
                        : c == _picked
                            ? AppColors.red.withValues(alpha: 0.15)
                            : null,
              ),
              onPressed: () => _pick(c),
              child: Text(c, style: const TextStyle(fontSize: 16)),
            ),
          ),
        if (_picked != null && (m.example ?? '').isNotEmpty)
          ResultBanner(ok: _picked == m.fix, text: '${_picked == m.fix ? 'Đúng rồi!' : 'Đáp án: ${m.fix}'}\n${m.example}'),
      ];

  List<Widget> _sentenceBody(Mistake m) => [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.source == 'toeic' || m.source == 'test' ? 'Câu hỏi bạn làm sai:' : 'Câu bạn từng nói / viết sai:',
                    style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 6),
                Text(m.wrong,
                    key: const Key('mistake-wrong'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.red)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('mistake-input'),
          controller: _input,
          enabled: !_revealed,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: m.source == 'toeic' || m.source == 'test'
                ? 'Gõ đáp án đúng (không bắt buộc)'
                : 'Gõ lại câu đúng (không bắt buộc)',
          ),
        ),
        const SizedBox(height: 10),
        if (!_revealed)
          FilledButton.icon(
            key: const Key('mistake-reveal'),
            icon: const Icon(Icons.visibility_rounded),
            onPressed: _reveal,
            label: const Text('Xem đáp án'),
          )
        else ...[
          ResultBanner(
            ok: _autoOk ?? true,
            text: [
              if (_autoOk == true) 'Chính xác!',
              if (_autoOk == false) 'Chưa khớp. Đáp án:',
              '✅ ${m.fix}',
              if ((m.note ?? '').isNotEmpty) m.note!,
            ].join('\n'),
          ),
          if (_autoOk == null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const Key('mistake-no'),
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.red.withValues(alpha: 0.12), foregroundColor: AppColors.red),
                    onPressed: () => _self(false),
                    child: const Text('Chưa nhớ'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('mistake-yes'),
                    style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                    onPressed: () => _self(true),
                    child: const Text('Mình nhớ rồi'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ];
}
