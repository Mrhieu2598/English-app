import 'dart:math';

import 'package:english_app/main.dart';
import 'package:english_app/screens/confirm_screen.dart';
import 'package:english_app/screens/listening_test_screen.dart';
import 'package:english_app/screens/writing_test_screen.dart';
import 'package:english_app/services/db.dart';
import 'package:english_app/services/settings.dart';
import 'package:english_app/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> pumpApp(WidgetTester tester, {bool openConfirm = false}) async {
  usePhoneSize(tester);
  await tester.pumpWidget(EnglishApp(openConfirm: openConfirm));
  await tester.pumpAndSettle();
}

Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Học [n] từ mới (bấm "Nhớ rồi" hết) để có dữ liệu cho test.
Future<void> learnWords(int n) async {
  final ws = await AppDb.instance.newWords(n);
  for (final w in ws) {
    await AppDb.instance.recordAnswer(w, true);
  }
}

/// Cuộn danh sách trên cùng tới khi thấy [f] rồi bấm (cho mục nằm cuối danh sách dài).
Future<void> scrollAndTap(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).last);
  await tapAndSettle(tester, f);
}

Finder get passageList => find
    .descendant(of: find.byKey(const Key('passage-list')), matching: find.byType(Scrollable))
    .first;

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  usePhoneSize(tester);
  await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  setUp(setUpApp);
  tearDown(tearDownApp);

  testWidgets('Trang chủ hiện chuỗi ngày và 4 ô học, không có lỗi bố cục', (tester) async {
    await pumpApp(tester);
    expect(find.text('Học tiếng Anh mỗi ngày'), findsOneWidget);
    expect(find.text('0 ngày liên tiếp'), findsOneWidget);
    expect(find.byKey(const Key('home-confirm')), findsOneWidget);
    for (final k in ['tile-new', 'tile-review', 'tile-talk', 'tile-test']) {
      expect(find.byKey(Key(k)), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Chữ hệ thống phóng to 130%: các tab không bị tràn bố cục', (tester) async {
    usePhoneSize(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await learnWords(3);
    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await tester.pumpAndSettle();
    for (final tab in ['Từ vựng', 'Nói', 'Test', 'Cài đặt', 'Trang chủ']) {
      await tapAndSettle(tester, find.text(tab).last);
      expect(tester.takeException(), isNull, reason: tab);
    }
    await tapAndSettle(tester, find.byKey(const Key('tile-new')));
    await tapAndSettle(tester, find.byKey(const Key('show-meaning')));
    expect(tester.takeException(), isNull, reason: 'thẻ từ');
  });

  testWidgets('Màn hình nhỏ 320 x 640: không tràn bố cục ở mọi tab', (tester) async {
    tester.view.physicalSize = const Size(320 * 2, 640 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.15;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await learnWords(5);
    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Trang chủ');
    for (final tab in ['Từ vựng', 'Nói', 'Test', 'Cài đặt']) {
      await tapAndSettle(tester, find.text(tab).last);
      expect(tester.takeException(), isNull, reason: tab);
    }
    await tapAndSettle(tester, find.text('Từ vựng').last);
    await tapAndSettle(tester, find.byKey(const Key('topic-1')));
    expect(find.text('1/10'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('show-meaning')));
    expect(tester.takeException(), isNull, reason: 'thẻ từ');
  });

  testWidgets('Bấm "Bắt đầu học hôm nay" thì ghi buổi học và tắt nhắc', (tester) async {
    await pumpApp(tester);
    final before = reminder.rescheduled;
    await tapAndSettle(tester, find.byKey(const Key('home-confirm')));
    expect(find.text('✅ Hôm nay đã vào học. Giỏi lắm!'), findsOneWidget);
    expect(find.text('1 ngày liên tiếp'), findsOneWidget);
    expect(await AppDb.instance.confirmedOn(DateTime.now()), isTrue);
    expect(reminder.rescheduled, greaterThan(before));
  });

  testWidgets('Mở từ thông báo: màn hình xác nhận -> Trang chủ', (tester) async {
    await pumpApp(tester, openConfirm: true);
    expect(find.text('Đến giờ học rồi!'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('confirm-start')));
    expect(find.byType(HomeShell), findsOneWidget);
    expect(await AppDb.instance.confirmedOn(DateTime.now()), isTrue);
  });

  testWidgets('Học 10 từ mới từ đầu đến cuối', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-new')));
    expect(find.text('office'), findsOneWidget);
    expect(media.spoken, contains('office')); // tự đọc từ khi mở thẻ
    // Xem nghĩa + đọc thử
    await tapAndSettle(tester, find.byKey(const Key('show-meaning')));
    expect(find.text('văn phòng'), findsOneWidget);
    await tapAndSettle(tester, find.text('Đọc thử'));
    expect(find.textContaining('Chuẩn!'), findsOneWidget);
    // Bấm "Nhớ rồi" 10 lần, bấm nhanh liên tiếp không được nhảy cóc
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byKey(const Key('btn-remember')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Xong rồi!'), findsOneWidget);
    await tapAndSettle(tester, find.text('Tuyệt'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(find.text('Học tiếng Anh mỗi ngày'), findsOneWidget);
    expect(await AppDb.instance.countLearned(), 10);
    expect(find.textContaining('Đã học 10 từ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đọc sai thì báo lỗi phát âm', (tester) async {
    speech.nextText = 'offers';
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-new')));
    await tapAndSettle(tester, find.text('Đọc thử'));
    expect(find.textContaining('App nghe thành'), findsOneWidget);
  });

  testWidgets('Ôn tập khi chưa có từ đến hạn thì báo nhẹ nhàng', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-review')));
    expect(find.textContaining('Chưa có từ nào đến hạn'), findsOneWidget);
  });

  testWidgets('Tab Từ vựng: 10 chủ đề, mở được từng chủ đề', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Từ vựng'));
    expect(find.text('Chủ đề từ vựng'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      final f = find.byKey(Key('topic-$i'));
      await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect(find.text('1/10'), findsOneWidget, reason: 'chủ đề $i');
      await tester.tap(find.byKey(const Key('btn-forgot')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(find.text('1/10 từ'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nói với AI: AI mở lời, gõ câu, nhận sửa lỗi, đọc to', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-talk')));
    expect(find.text('Nói chuyện với AI'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('scenario-0')));
    expect(find.text('Hello! What is your name?'), findsOneWidget);
    expect(media.spoken, contains('Hello! What is your name?'));
    await tester.enterText(find.byKey(const Key('chat-input')), 'my name is hieu');
    await tapAndSettle(tester, find.byKey(const Key('chat-send')));
    expect(find.text('my name is hieu'), findsOneWidget);
    expect(find.text('Nice to meet you! Where are you from?'), findsOneWidget);
    expect(find.textContaining('Viết hoa tên riêng'), findsOneWidget);
    // Lịch sử gửi cho AI luôn bắt đầu bằng lượt của người dùng
    expect(gemini.chats.last.first.role, 'user');
    // Micro: chữ nghe được hiện vào ô nhập
    speech.nextText = 'I am from Hanoi';
    await tapAndSettle(tester, find.byKey(const Key('chat-mic')));
    expect(find.text('I am from Hanoi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nói với AI: lỗi key thì hiện lỗi và nút Thử lại', (tester) async {
    gemini.fail = true;
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Nói'));
    await tapAndSettle(tester, find.byKey(const Key('scenario-2')));
    expect(find.textContaining('API key không đúng'), findsOneWidget);
    gemini.fail = false;
    await tapAndSettle(tester, find.text('Thử lại'));
    expect(find.text('Hello! What is your name?'), findsOneWidget);
  });

  testWidgets('Test: chưa học đủ 4 từ thì chưa cho làm', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-test')));
    await tapAndSettle(tester, find.byKey(const Key('test-listening')));
    expect(find.textContaining('Học ít nhất 4 từ'), findsOneWidget);
  });

  testWidgets('Listening: làm hết 10 câu, trả lời đúng hết', (tester) async {
    await learnWords(12);
    final pool = await AppDb.instance.learnedWords();
    await pumpScreen(tester, ListeningTestScreen(pool: pool, random: Random(1)));
    for (var i = 0; i < 10; i++) {
      expect(find.text('${i + 1}/10'), findsOneWidget);
      final w = pool[i];
      if (find.byKey(const Key('listen-input')).evaluate().isNotEmpty) {
        await tester.enterText(find.byKey(const Key('listen-input')), ' ${w.word.toUpperCase()} ');
        await tapAndSettle(tester, find.byKey(const Key('listen-check')));
      } else {
        await tapAndSettle(tester, find.widgetWithText(OutlinedButton, w.meaningVi));
      }
      expect(find.textContaining('Đúng rồi!'), findsOneWidget, reason: 'câu ${i + 1}');
      await tapAndSettle(tester, find.byKey(const Key('listen-next')));
    }
    expect(find.text('Bạn đúng 10 / 10 câu.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Listening: trả lời sai thì hiện đáp án và đưa từ vào ôn', (tester) async {
    await learnWords(6);
    final pool = await AppDb.instance.learnedWords();
    await pumpScreen(tester, ListeningTestScreen(pool: pool, random: Random(2)));
    if (find.byKey(const Key('listen-input')).evaluate().isNotEmpty) {
      await tester.enterText(find.byKey(const Key('listen-input')), 'wrong');
      await tapAndSettle(tester, find.byKey(const Key('listen-check')));
    } else {
      final wrong = find.byWidgetPredicate((w) =>
          w is OutlinedButton && (w.child as Text).data != pool[0].meaningVi);
      await tapAndSettle(tester, wrong.first);
    }
    expect(find.textContaining('Đáp án:'), findsOneWidget);
    expect(await AppDb.instance.countDue(), 0); // đến hạn sau 10 phút
    final w = (await AppDb.instance.learnedWords()).firstWhere((x) => x.id == pool[0].id);
    expect(w.intervalDays, 0);
  });

  testWidgets('Writing: điền/dịch từ rồi viết câu cho AI chấm', (tester) async {
    await learnWords(10);
    final pool = await AppDb.instance.learnedWords();
    await pumpScreen(tester, WritingTestScreen(pool: pool, random: Random(3)));
    for (var i = 0; i < 8; i++) {
      // Dạng chia của từ trong câu ví dụ cũng được chấp nhận
      await tester.enterText(find.byKey(const Key('write-input')), pool[i].word);
      await tapAndSettle(tester, find.byKey(const Key('write-check')));
      expect(find.textContaining('Đúng rồi!'), findsOneWidget, reason: pool[i].word);
      await tapAndSettle(tester, find.byKey(const Key('write-next')));
    }
    expect(find.text('Gửi AI chấm'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('write-input')), 'I go to the office.');
    await tapAndSettle(tester, find.byKey(const Key('write-check')));
    expect(find.textContaining('Điểm: 8/10'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('write-next')));
    expect(find.text('Bạn đạt 9 / 9 câu.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cài đặt: tắt "nhắc mãi" thì hiện giờ chốt; lưu key', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Cài đặt'));
    expect(find.text('Giờ chốt (ngừng nhắc)'), findsNothing);
    final before = reminder.rescheduled;
    await tapAndSettle(tester, find.byKey(const Key('set-until')));
    expect(find.text('Giờ chốt (ngừng nhắc)'), findsOneWidget);
    expect(Settings.instance.untilConfirmed, isFalse);
    expect(reminder.rescheduled, greaterThan(before));
    await tester.enterText(find.byKey(const Key('set-gemini')), '  abc123  ');
    await tapAndSettle(tester, find.byKey(const Key('set-save')));
    expect(await Settings.instance.geminiKey(), 'abc123');
    expect(find.text('Đã lưu ✅'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Màn hình xác nhận mở từ trong app thì đóng lại về chỗ cũ', (tester) async {
    await pumpScreen(tester, Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ConfirmScreen())),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tapAndSettle(tester, find.text('open'));
    await tapAndSettle(tester, find.byKey(const Key('confirm-start')));
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('Đọc thử có Gemini key: ghi âm, AI chấm điểm và gợi ý', (tester) async {
    Settings.fakeSecure!['geminiKey'] = 'test-key';
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-new')));
    await tapAndSettle(tester, find.byKey(const Key('btn-pronounce')));
    expect(find.textContaining('Đang ghi âm'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('btn-pronounce'))); // bấm dừng
    expect(recorder.started, 1);
    expect(gemini.pronounced, ['office']);
    expect(find.textContaining('Điểm: 6/10'), findsOneWidget);
    expect(find.textContaining('OF-fice'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đọc thử tự dừng sau 4 giây', (tester) async {
    Settings.fakeSecure!['geminiKey'] = 'test-key';
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-new')));
    await tapAndSettle(tester, find.byKey(const Key('btn-pronounce')));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Điểm: 6/10'), findsOneWidget);
  });

  testWidgets('Nói live: mặc định là chế độ live, hiện lời thoại, kết thúc có nhận xét',
      (tester) async {
    await Settings.instance.setChatMode('live');
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-talk')));
    await tester.tap(find.byKey(const Key('scenario-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final s = lastLive!;
    expect(s.prompt, contains('English'));
    expect(find.byKey(const Key('live-end')), findsOneWidget);
    s.say('ai', 'Hello! ');
    s.say('ai', 'What is your name?', append: true);
    s.say('user', 'I from Hanoi');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hello! What is your name?'), findsOneWidget);
    expect(find.text('I from Hanoi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('live-end')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(s.stopped, isTrue);
    expect(gemini.reviewed!.length, 2);
    expect(find.text('✅ I am from Hanoi.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nói live: thiếu key thì báo lỗi và có nút Bắt đầu lại', (tester) async {
    await Settings.instance.setChatMode('live');
    liveFailWith = 'Chưa có Gemini API key. Vào Cài đặt để nhập.';
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-talk')));
    await tapAndSettle(tester, find.byKey(const Key('scenario-0')));
    expect(find.textContaining('API key'), findsOneWidget);
    expect(find.byKey(const Key('live-start')), findsOneWidget);
  });

  testWidgets('Chuyển chế độ nói chuyện được lưu lại', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('tile-talk')));
    await tapAndSettle(tester, find.text('Nói live'));
    expect(Settings.instance.chatMode, 'live');
  });

  testWidgets('Chọn trình độ 150 -> mục tiêu 750: tạo lộ trình, trang chủ đổi theo',
      (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.byKey(const Key('home-level')));
    await tapAndSettle(tester, find.byKey(const Key('start-0')));
    await tapAndSettle(tester, find.byKey(const Key('target-2')));
    expect(find.textContaining('150 → 750'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('level-save')));
    expect(find.text('TOEIC 150 → 750'), findsOneWidget);
    expect(Settings.instance.levelChosen, isTrue);
    expect(Settings.instance.newWordsPerDay, 8);
    expect(find.byKey(const Key('stage-0')), findsOneWidget);
    expect(find.text('👉 Bạn đang ở đây'), findsOneWidget);
    // Lên chặng 2
    await scrollAndTap(tester, find.byKey(const Key('stage-done')));
    await tapAndSettle(tester, find.byKey(const Key('stage-confirm')));
    expect(Settings.instance.stageIndex, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-roadmap')), findsOneWidget);
    expect(find.textContaining('Chặng 2/'), findsOneWidget);
    expect(find.textContaining('8 từ hôm nay'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nghe đoạn văn: tự đọc từng câu, ẩn lời, làm bài, chấm điểm', (tester) async {
    await Settings.instance.setLevel(350, 750);
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Test'));
    await tapAndSettle(tester, find.byKey(const Key('test-listen-passage')));
    expect(gemini.passageKinds, ['listening']);
    expect(gemini.passageLevel!.cefr, 'A2');
    expect(find.text('Office Announcement'), findsOneWidget);
    expect(media.spoken, contains('The meeting starts at nine.'));
    expect(find.byKey(const Key('passage-text')), findsNothing); // chưa cho xem lời
    await tapAndSettle(tester, find.byKey(const Key('pq-0-1')));
    await tapAndSettle(tester, find.byKey(const Key('pq-1-0')));
    await tapAndSettle(tester, find.byKey(const Key('passage-submit')));
    await tester.scrollUntilVisible(find.byKey(const Key('passage-result')), 300,
        scrollable: passageList);
    expect(find.textContaining('Đúng 1/2'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('passage-text')), -300,
        scrollable: passageList);
    expect(find.textContaining('bring your laptop'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đọc đoạn văn: hiện bài, bản dịch, đúng hết', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Test'));
    await tapAndSettle(tester, find.byKey(const Key('test-reading')));
    expect(find.text('Email from HR'), findsOneWidget);
    expect(find.byKey(const Key('passage-text')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('passage-translate')));
    expect(find.text('Chào buổi sáng mọi người.'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('pq-0-1')));
    await tapAndSettle(tester, find.byKey(const Key('pq-1-2')));
    await tapAndSettle(tester, find.byKey(const Key('passage-submit')));
    await tester.scrollUntilVisible(find.textContaining('announcement  ·'), 300,
        scrollable: passageList);
    expect(find.textContaining('Đúng 2/2'), findsOneWidget);
    expect(find.textContaining('announcement  ·'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đoạn văn: lỗi key thì báo lỗi và Thử lại được', (tester) async {
    gemini.fail = true;
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Test'));
    await tapAndSettle(tester, find.byKey(const Key('test-reading')));
    expect(find.textContaining('API key'), findsOneWidget);
    gemini.fail = false;
    await tapAndSettle(tester, find.text('Thử lại'));
    expect(find.text('Email from HR'), findsOneWidget);
  });

  testWidgets('Viết đoạn văn: đếm từ, nộp, AI chấm và có bài mẫu', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Test'));
    await scrollAndTap(tester, find.byKey(const Key('test-essay')));
    expect(find.byKey(const Key('essay-task')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('essay-input')), 'Dear manager, I want rest on Friday because I am sick. Thank you.');
    await tester.pumpAndSettle();
    expect(find.text('13 từ'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('essay-submit')));
    expect(gemini.essay, contains('Friday'));
    expect(find.byKey(const Key('essay-result')), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.textContaining('take a day off on Friday'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Thanh điều hướng dưới chuyển đủ 5 tab', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Từ vựng'));
    expect(find.text('Chủ đề từ vựng'), findsOneWidget);
    await tapAndSettle(tester, find.text('Nói'));
    expect(find.text('Nói chuyện với AI'), findsOneWidget);
    await tapAndSettle(tester, find.text('Test'));
    expect(find.text('Bài test'), findsOneWidget);
    await tapAndSettle(tester, find.text('Cài đặt').last);
    expect(find.byKey(const Key('set-level')), findsOneWidget);
    await tapAndSettle(tester, find.text('Trang chủ'));
    expect(find.text('Học tiếng Anh mỗi ngày'), findsOneWidget);
  });

  testWidgets('Cài đặt: nút thêm widget ra màn hình chính', (tester) async {
    await pumpApp(tester);
    await tapAndSettle(tester, find.text('Cài đặt').last);
    await tapAndSettle(tester, find.byKey(const Key('set-widget')));
    expect(homeWidget.pins, 1);
    expect(find.textContaining('widget'), findsWidgets);
  });
}
