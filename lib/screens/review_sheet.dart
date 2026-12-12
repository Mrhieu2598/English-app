import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/gemini_service.dart';
import '../services/media_service.dart';
import '../theme.dart';
import 'scenarios_screen.dart';

/// Thẻ nhiệm vụ đóng vai ở đầu buổi nói.
class MissionCard extends StatelessWidget {
  final Scenario scenario;
  const MissionCard({super.key, required this.scenario});

  @override
  Widget build(BuildContext context) {
    if (scenario.mission.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('mission-card'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: scenario.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scenario.color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🎯 Nhiệm vụ của bạn (${scenario.subtitle})',
              style: TextStyle(fontWeight: FontWeight.w800, color: scenario.color)),
          const SizedBox(height: 6),
          for (final (i, m) in scenario.mission.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('${i + 1}. $m'),
            ),
          const SizedBox(height: 4),
          const Text('Xong thì bấm "Kết thúc" để AI nhận xét cả buổi.',
              style: TextStyle(color: Colors.black54, fontSize: 13)),
        ],
      ),
    );
  }
}

/// Gọi AI nhận xét buổi nói, lưu lỗi vào sổ lỗi sai rồi hiện bảng nhận xét.
/// Trả về false nếu lỗi.
Future<bool> reviewConversationAndShow(
  BuildContext context, {
  required List<ChatMessage> messages,
  required Scenario scenario,
  VoidCallback? onReviewed,
}) async {
  try {
    final r = await GeminiService.instance.reviewConversation(
      messages,
      mission: scenario.mission.isEmpty ? null : scenario.goalEn,
    );
    for (final it in (r['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>()) {
      await AppDb.instance.addSentenceMistake(
          '${it['said'] ?? ''}', '${it['better'] ?? ''}', 'roleplay',
          note: '${it['why'] ?? ''}');
    }
    onReviewed?.call(); // tắt vòng xoay trước khi mở bảng nhận xét
    if (!context.mounted) return true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ConversationReviewSheet(review: r, scenario: scenario),
    );
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    return false;
  }
}

class ConversationReviewSheet extends StatelessWidget {
  final Map<String, dynamic> review;
  final Scenario scenario;
  const ConversationReviewSheet({super.key, required this.review, required this.scenario});

  static const _scoreNames = {
    'fluency': 'Trôi chảy',
    'grammar': 'Ngữ pháp',
    'vocabulary': 'Từ vựng',
    'task': 'Hoàn thành nhiệm vụ',
  };

  @override
  Widget build(BuildContext context) {
    final items = (review['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final scores = (review['scores'] as Map<String, dynamic>?) ?? const {};
    final phrases = (review['phrases'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        key: const Key('review-sheet'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('📝 Nhận xét buổi ${scenario.mission.isEmpty ? 'nói' : 'đóng vai'}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('${review['summary'] ?? ''}', style: const TextStyle(fontSize: 16)),
          if (scores.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final e in _scoreNames.entries)
              if (scores[e.key] is num)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(width: 150, child: Text(e.value)),
                      Expanded(
                        child: RoundProgress(
                          value: ((scores[e.key] as num) / 10).clamp(0, 1).toDouble(),
                          color: scenario.color,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${scores[e.key]}/10', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
          ],
          const SizedBox(height: 12),
          if (items.isEmpty)
            const ResultBanner(ok: true, text: 'Không có lỗi đáng kể. Giỏi lắm!')
          else
            const Text('Các câu nên sửa (đã lưu vào Sổ lỗi sai):',
                style: TextStyle(fontWeight: FontWeight.w700)),
          for (final it in items)
            Card(
              color: AppColors.background,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('❌ ${it['said']}', style: const TextStyle(color: AppColors.red, fontSize: 15)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text('✅ ${it['better']}',
                              style: const TextStyle(
                                  color: AppColors.green, fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          color: AppColors.violet,
                          icon: const Icon(Icons.volume_up_rounded),
                          onPressed: () => MediaService.instance.speak('${it['better']}'),
                        ),
                      ],
                    ),
                    Text('${it['why']}', style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            ),
          if (phrases.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('💬 Mẫu câu hay cho tình huống này',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            for (final p in phrases)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${p['en']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${p['vi']}'),
                trailing: IconButton(
                  color: AppColors.violet,
                  icon: const Icon(Icons.volume_up_rounded),
                  onPressed: () => MediaService.instance.speak('${p['en']}'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
