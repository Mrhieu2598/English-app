// Chạy trên điện thoại/máy ảo Android thật, với plugin thật
// (SQLite, thông báo, TTS, micro). Không cần Gemini key.
import 'package:english_app/main.dart' as app;
import 'package:english_app/services/db.dart';
import 'package:english_app/services/reminder_service.dart';
import 'package:english_app/services/widget_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> settle(WidgetTester tester, [int seconds = 2]) async {
  // Không dùng pumpAndSettle mãi mãi: TTS/âm thanh có thể giữ animation.
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester tester, Finder f) async {
  // Danh sách dài chỉ dựng phần đang thấy: cuộn xuống (rồi lên) cho tới khi thấy.
  if (f.evaluate().isEmpty) {
    try {
      await tester.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
    } catch (_) {
      await tester.scrollUntilVisible(f, -250, scrollable: find.byType(Scrollable).first);
    }
  }
  await tester.ensureVisible(f);
  await settle(tester, 1);
  await tester.tap(f);
  await settle(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Đi qua toàn bộ app trên Android', (tester) async {
    final sw = Stopwatch()..start();
    app.main();
    await settle(tester, 6);
    expect(find.text('Học tiếng Anh mỗi ngày'), findsOneWidget);
    debugPrint('Mở app mất ${sw.elapsedMilliseconds} ms');

    // Lịch nhắc thật được đặt trên Android
    final n = await ReminderService.instance.reschedule();
    debugPrint('Đã đặt $n thông báo');
    expect(n, greaterThan(0));
    final pending = await ReminderService.instance.plugin.pendingNotificationRequests();
    expect(pending.length, n);

    // Học 3 từ mới
    await tap(tester, find.byKey(const Key('tile-new')));
    expect(find.text('1/10'), findsOneWidget);
    await tap(tester, find.byKey(const Key('play-word')));
    await tap(tester, find.byKey(const Key('show-meaning')));
    for (var i = 0; i < 3; i++) {
      await tap(tester, find.byKey(const Key('btn-remember')));
    }
    expect(find.text('4/10'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(await AppDb.instance.countLearned(), greaterThanOrEqualTo(3));

    // Từ vựng
    await tap(tester, find.text('Từ vựng'));
    expect(find.text('Chủ đề từ vựng'), findsOneWidget);
    await tap(tester, find.byKey(const Key('topic-1')));
    expect(find.text('1/10'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    // Nói với AI (không có key -> phải hiện lỗi rõ ràng, không treo)
    await tap(tester, find.text('Nói'));
    // Mặc định: chế độ nói live
    await tap(tester, find.byKey(const Key('scenario-0')));
    await settle(tester, 3);
    expect(find.textContaining('API key'), findsOneWidget);
    expect(find.byKey(const Key('live-start')), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    // Chế độ bấm để nói (cuộn lên đầu vì màn hình máy ảo nhỏ)
    await tester.scrollUntilVisible(find.byKey(const Key('chat-mode')), -200,
        scrollable: find
            .ancestor(of: find.byKey(const Key('scenario-0')), matching: find.byType(Scrollable))
            .first);
    await tap(tester, find.text('Bấm để nói'));
    await tap(tester, find.byKey(const Key('scenario-0')));
    await settle(tester, 3);
    expect(find.textContaining('API key'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    // Test: học thêm cho đủ từ rồi làm Listening
    final ws = await AppDb.instance.newWords(5);
    for (final w in ws) {
      await AppDb.instance.recordAnswer(w, true);
    }
    await tap(tester, find.text('Test'));
    await tap(tester, find.byKey(const Key('test-listening')));
    expect(find.text('🎧 Listening'), findsOneWidget); // số câu = số từ đã học (tối đa 10)
    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.byKey(const Key('test-writing')));
    expect(find.text('✍️ Writing'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    // Đoạn văn dài cần Gemini key: không có key thì báo lỗi, không treo
    await tap(tester, find.byKey(const Key('test-reading')));
    await settle(tester, 3);
    expect(find.textContaining('API key'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    // Chọn trình độ và xem lộ trình
    await tap(tester, find.text('Trang chủ'));
    await tap(tester, find.byKey(const Key('home-level')));
    await tap(tester, find.byKey(const Key('start-1')));
    await tap(tester, find.byKey(const Key('target-2')));
    await tap(tester, find.byKey(const Key('level-save')));
    expect(find.text('TOEIC 350 → 750'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.byKey(const Key('home-roadmap')), findsOneWidget);

    // Widget màn hình chính: dữ liệu được lưu cho widget Android
    await WidgetService.instance.update();
    expect(await HomeWidget.getWidgetData<String>('wotd_last'), isNotNull);
    expect(await HomeWidget.getWidgetData<String>('streak'), isNotNull);

    // Trò chơi
    await tap(tester, find.byKey(const Key('home-games')));
    await tap(tester, find.byKey(const Key('game-daily-word')));
    await tap(tester, find.byKey(const Key('dw-key-a')));
    await tap(tester, find.byKey(const Key('dw-enter')));
    expect(find.byKey(const Key('dw-msg')), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.byKey(const Key('game-sentence')));
    expect(find.byKey(const Key('sg-clue')), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tester.pageBack();
    await settle(tester);

    // Cài đặt
    await tap(tester, find.text('Cài đặt'));
    await tap(tester, find.byKey(const Key('set-until')));
    expect(find.text('Giờ chốt (ngừng nhắc)'), findsOneWidget);
    await tap(tester, find.byKey(const Key('set-until')));

    // Xác nhận vào học
    await tap(tester, find.text('Trang chủ'));
    await tap(tester, find.byKey(const Key('home-confirm')));
    expect(find.text('✅ Hôm nay đã vào học. Giỏi lắm!'), findsOneWidget);
    debugPrint('Xong toàn bộ trong ${sw.elapsedMilliseconds} ms');
  });
}
