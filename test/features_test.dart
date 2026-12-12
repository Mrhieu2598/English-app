import 'dart:convert';

import 'package:english_app/main.dart';
import 'package:english_app/models.dart';
import 'package:english_app/screens/learn_screen.dart';
import 'package:english_app/screens/mistakes_screen.dart';
import 'package:english_app/screens/progress_screen.dart';
import 'package:english_app/screens/scenarios_screen.dart';
import 'package:english_app/screens/shadowing_screen.dart';
import 'package:english_app/screens/toeic_mini_screen.dart';
import 'package:english_app/services/db.dart';
import 'package:english_app/services/gemini_service.dart';
import 'package:english_app/services/progress.dart';
import 'package:english_app/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> scrollAndTap(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).last);
  await tapAndSettle(tester, f);
}

Future<void> pumpPage(WidgetTester tester, Widget page) async {
  usePhoneSize(tester);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

Future<List<Word>> learn(int n) async {
  final ws = await AppDb.instance.newWords(n);
  for (final w in ws) {
    await AppDb.instance.recordAnswer(w, true);
  }
  return ws;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpApp);
  tearDown(tearDownApp);

  group('Ôn tập ngắt quãng', () {
    test('4 mức: Quên 10 phút, Khó giữ nguyên, Nhớ lên 1 bậc, Dễ lên 2 bậc', () {
      expect(AppDb.nextInterval(0, AppDb.again), 0);
      expect(AppDb.nextInterval(0, AppDb.hard), 1);
      expect(AppDb.nextInterval(0, AppDb.good), 1);
      expect(AppDb.nextInterval(0, AppDb.easy), 3);
      expect(AppDb.nextInterval(3, AppDb.hard), 3);
      expect(AppDb.nextInterval(3, AppDb.good), 7);
      expect(AppDb.nextInterval(3, AppDb.easy), 14);
      expect(AppDb.nextInterval(240, AppDb.easy), 240);
      expect(AppDb.nextInterval(7, AppDb.again), 0);
      expect(intervalLabel(0), '10 phút');
      expect(intervalLabel(7), '7 ngày');
      expect(intervalLabel(60), '2 tháng');
    });

    test('ghi kết quả cập nhật thống kê từ mới / ôn tập', () async {
      final w = (await learn(1)).single;
      await AppDb.instance.recordGrade(w, AppDb.easy);
      expect(w.intervalDays, 7);
      final today = (await AppDb.instance.recentStats(1)).single;
      expect(today.newWords, 1);
      expect(today.reviews, 1);
    });

    testWidgets('từ đến hạn: 4 nút có ghi số ngày ôn tiếp theo', (tester) async {
      final ws = await learn(2);
      final reviewWords = await AppDb.instance.allWords();
      final due = reviewWords.where((w) => ws.any((x) => x.id == w.id)).toList();
      await pumpPage(tester, LearnScreen(title: 'Ôn tập', words: due));
      for (final k in ['btn-forgot', 'btn-hard', 'btn-remember', 'btn-easy']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.text('10 phút'), findsOneWidget);
      expect(find.text('7 ngày'), findsOneWidget); // Dễ: 1 -> 7
      await tapAndSettle(tester, find.byKey(const Key('btn-easy')));
      final w = (await AppDb.instance.wordById(due.first.id))!;
      expect(w.intervalDays, 7);
      expect(tester.takeException(), isNull);
    });
  });

  group('Sổ lỗi sai', () {
    test('từ sai nhiều lần chỉ lưu 1 dòng, đúng 2 lần liền thì sửa xong', () async {
      final db = AppDb.instance;
      final w = (await db.newWords(1)).single;
      await db.addWordMistake(w, 'test');
      await db.addWordMistake(w, 'game');
      var ms = await db.mistakes();
      expect(ms.length, 1);
      expect(ms.single.times, 2);
      expect(ms.single.wrong, w.word);
      expect(ms.single.fix, w.meaningVi);
      expect(ms.single.sourceName, 'Trò chơi');
      expect(await db.practiceMistake(ms.single, true), isFalse);
      expect(await db.practiceMistake(ms.single, false), isFalse);
      expect(await db.practiceMistake(ms.single, true), isFalse);
      expect(await db.practiceMistake(ms.single, true), isTrue);
      expect(await db.countMistakes(), 0);
      expect(await db.countMistakes(resolved: true), 1);
      // Sai lại thì mở lại lỗi.
      await db.addWordMistake(w, 'test');
      expect(await db.countMistakes(), 1);
    });

    testWidgets('nói với AI: câu bị sửa được lưu vào sổ', (tester) async {
      await tester.pumpWidget(const EnglishApp(openConfirm: false));
      usePhoneSize(tester);
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.byKey(const Key('tile-talk')));
      await tapAndSettle(tester, find.byKey(const Key('scenario-0')));
      await tester.enterText(find.byKey(const Key('chat-input')), 'my name is hieu');
      await tapAndSettle(tester, find.byKey(const Key('chat-send')));
      final ms = await AppDb.instance.mistakes(kind: 'sentence');
      expect(ms.single.wrong, 'my name is hieu');
      expect(ms.single.fix, contains('My name is Hieu'));
      expect(ms.single.source, 'chat');
    });

    testWidgets('màn sổ lỗi: ôn từ (chọn nghĩa) và câu (gõ lại)', (tester) async {
      final db = AppDb.instance;
      final w = (await db.newWords(1)).single;
      await db.addWordMistake(w, 'test');
      await db.addSentenceMistake('I from Hanoi', 'I am from Hanoi.', 'roleplay', note: 'Thiếu "am".');
      await pumpPage(tester, const MistakesScreen());
      expect(find.text('Từ (1)'), findsOneWidget);
      expect(find.text('Câu (1)'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('mistakes-practice')));
      for (var round = 0; round < 2; round++) {
        if (find.byKey(const Key('mistake-input')).evaluate().isNotEmpty) {
          await tester.enterText(find.byKey(const Key('mistake-input')), 'i am from hanoi');
          await tapAndSettle(tester, find.byKey(const Key('mistake-reveal')));
          expect(find.textContaining('Chính xác!'), findsOneWidget);
        } else {
          await tapAndSettle(tester, find.text(w.meaningVi));
          expect(find.textContaining('Đúng rồi!'), findsOneWidget);
        }
        await tapAndSettle(tester, find.byKey(const Key('mistake-next')));
      }
      expect(find.text('Xong lượt ôn lỗi!'), findsOneWidget);
      await tapAndSettle(tester, find.text('Tuyệt'));
      final left = await db.mistakes();
      expect(left.every((m) => m.rightStreak == 1), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Shadowing', () {
    test('so khớp từng từ', () {
      final a = wordAccuracy('I work in an office.', 'i work in an office');
      expect(a.$1, 100);
      expect(a.$2, isEmpty);
      final b = wordAccuracy('I work in an office.', 'I work office');
      expect(b.$1, 60);
      expect(b.$2, ['in', 'an']);
      expect(wordAccuracy('', 'hello').$1, 0);
    });

    testWidgets('có key: ghi âm, AI chấm, lưu điểm và lỗi', (tester) async {
      Settings.fakeSecure!['geminiKey'] = 'k';
      final ws = await AppDb.instance.newWords(2);
      await pumpPage(tester, ShadowingScreen(sentences: ws));
      expect(media.spoken, contains(ws.first.exampleEn));
      await tapAndSettle(tester, find.byKey(const Key('shadow-speak')));
      expect(find.textContaining('Đang ghi'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('shadow-speak'))); // dừng
      expect(gemini.shadowed, [ws.first.exampleEn]);
      expect(find.byKey(const Key('shadow-result')), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('7/10'), findsOneWidget);
      expect(find.textContaining('Hơi chậm'), findsOneWidget);
      expect((await AppDb.instance.recentStats(1)).single.shadowing, 1);
      expect((await AppDb.instance.mistakes(kind: 'sentence')).single.fix, ws.first.exampleEn);
      await tapAndSettle(tester, find.byKey(const Key('shadow-next')));
      expect(find.text('2/2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('không có key: dùng nhận giọng của điện thoại', (tester) async {
      final ws = await AppDb.instance.newWords(1);
      speech.nextText = ws.first.exampleEn;
      await pumpPage(tester, ShadowingScreen(sentences: ws));
      await tapAndSettle(tester, find.byKey(const Key('shadow-speak')));
      expect(find.text('100%'), findsOneWidget);
      expect(await AppDb.instance.countMistakes(), 0);
      await tapAndSettle(tester, find.byKey(const Key('shadow-next')));
      expect(find.text('Xong buổi shadowing!'), findsOneWidget);
    });
  });

  group('Thống kê, mục tiêu tuần, huy hiệu', () {
    test('cộng dồn số liệu theo ngày', () async {
      final db = AppDb.instance;
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await db.bumpStat('seconds', by: 600, day: yesterday);
      await db.bumpStat('seconds', by: 120);
      await db.bumpStat('speaking');
      final s = await db.recentStats(7);
      expect(s.length, 7);
      expect(s.last.minutes, 2);
      expect(s[5].minutes, 10);
      expect(s.last.speaking, 1);
      expect(s.last.studied, isTrue);
      expect(s[4].studied, isFalse);
      expect(await db.totalStat('seconds'), 720);
    });

    test('mục tiêu tuần: 5 ngày, 50 từ, 3 buổi nói', () {
      final now = DateTime(2026, 12, 12);
      final days = [
        for (var i = 0; i < 5; i++) DayStat(now, newWords: 10, speaking: i < 2 ? 1 : 0, shadowing: i == 4 ? 1 : 0),
      ];
      final g = Progress.goalsFrom(days);
      expect(g.map((x) => x.done), [5, 50, 3]);
      expect(g.every((x) => x.met), isTrue);
      final g2 = Progress.goalsFrom([DayStat(now, seconds: 100)]);
      expect(g2.map((x) => x.done), [0, 0, 0]);
    });

    test('ước tính TOEIC: chưa đủ 10 câu thì giữ điểm khởi đầu', () {
      expect(Progress.estimateToeic(start: 350, answered: 5, correct: 5), 350);
      final low = Progress.estimateToeic(start: 350, answered: 60, correct: 15);
      final high = Progress.estimateToeic(start: 350, answered: 60, correct: 54);
      expect(low, lessThan(350));
      expect(high, greaterThan(700));
      expect(high % 5, 0);
      expect(Progress.estimateToeic(start: 350, answered: 100, correct: 100), lessThanOrEqualTo(990));
    });

    test('huy hiệu mở một lần, lưu lại', () async {
      expect(await Progress.check(), isEmpty);
      await learn(3);
      final fresh = await Progress.check();
      expect(fresh.map((b) => b.id), ['first-word']);
      expect(Settings.instance.badges.containsKey('first-word'), isTrue);
      expect(await Progress.check(), isEmpty);
    });

    testWidgets('màn Tiến độ: TOEIC ước tính, 2 biểu đồ, huy hiệu; đổi 30 ngày', (tester) async {
      await learn(4);
      await AppDb.instance.bumpStat('seconds', by: 1800);
      await pumpPage(tester, const ProgressScreen());
      expect(find.byKey(const Key('toeic-estimate')), findsOneWidget);
      expect(find.text('350'), findsOneWidget);
      expect(find.byKey(const Key('chart-minutes')), findsOneWidget);
      expect(find.textContaining('Tổng 30 phút'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('chart-words')), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('Tổng 4 từ'), findsOneWidget);
      expect(find.textContaining('Huy hiệu mới'), findsOneWidget);
      await tapAndSettle(tester, find.text('30 ngày'));
      expect(find.textContaining('trung bình 1 phút/ngày'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('badge-first-word')), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Đã mở'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('màn Tiến độ trên máy nhỏ 320 x 640 không tràn', (tester) async {
      tester.view.physicalSize = const Size(640, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.15;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const MaterialApp(home: ProgressScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('trang chủ có mục Luyện thêm và mục tiêu tuần', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(const EnglishApp(openConfirm: false));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('home-goals')), 300,
          scrollable: find.byType(Scrollable).first);
      for (final k in ['tile-shadowing', 'tile-toeic', 'tile-mistakes', 'tile-progress', 'home-goals']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.text('Mục tiêu tuần: đạt 0/3'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('tile-progress')));
      expect(find.text('Tiến độ của bạn'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Đóng vai tình huống', () {
    testWidgets('có nhiệm vụ, kết thúc thì AI chấm điểm và lưu lỗi vào sổ', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(const EnglishApp(openConfirm: false));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.text('Nói'));
      await scrollAndTap(tester, find.byKey(const Key('scenario-2')));
      expect(find.byKey(const Key('mission-card')), findsOneWidget);
      expect(find.textContaining('Gọi 1 món chính'), findsOneWidget);
      expect(gemini.chats, isNotEmpty);
      await tester.enterText(find.byKey(const Key('chat-input')), 'I want pho');
      await tapAndSettle(tester, find.byKey(const Key('chat-send')));
      await tapAndSettle(tester, find.byKey(const Key('chat-end')));
      expect(gemini.reviewMission, contains('order a main dish'));
      expect(find.byKey(const Key('review-sheet')), findsOneWidget);
      expect(find.text('Hoàn thành nhiệm vụ'), findsOneWidget);
      expect(find.text('8/10'), findsOneWidget);
      expect(find.text('Nice to meet you.'), findsOneWidget);
      final ms = await AppDb.instance.mistakes(kind: 'sentence');
      expect(ms.map((m) => m.wrong), contains('I from Hanoi'));
      expect((await AppDb.instance.recentStats(1)).single.speaking, 1);
      expect(tester.takeException(), isNull);
    });

    test('đề cho AI có mục tiêu của người học', () {
      const sc = ScenariosScreen.scenarios;
      expect(sc.length, 12);
      expect(sc.every((s) => s.mission.isNotEmpty && s.goalEn.isNotEmpty), isTrue);
      expect(sc[2].fullPrompt, contains("learner's goal"));
    });
  });

  group('TOEIC mini', () {
    test('đọc đề từ JSON: bỏ câu sai định dạng, xếp theo Part', () {
      final items = ToeicItem.listFromJson([
        ...fakeToeicJson().reversed,
        {'part': 2, 'audio': 'x', 'question': 'q', 'options': ['a', 'b', 'c', 'd'], 'answer': 0},
        {'part': 3, 'audio': '', 'question': 'q', 'options': ['a', 'b', 'c', 'd'], 'answer': 0},
        {'part': 9, 'question': 'q', 'options': ['a', 'b', 'c', 'd'], 'answer': 0},
      ]);
      expect(items.length, 10);
      expect(items.map((i) => i.part), [1, 2, 2, 3, 4, 5, 5, 6, 7, 7]);
      expect(items[1].options.length, 3);
      expect(items.first.optionsHidden, isTrue);
      expect(items[3].optionsHidden, isFalse);
    });

    testWidgets('làm 10 câu: Part 1-2 đọc đáp án, chấm, lưu kết quả và lỗi', (tester) async {
      Settings.fakeSecure!['geminiKey'] = 'k';
      await pumpPage(tester, const ToeicMiniScreen());
      expect(gemini.toeicSets, 1);
      expect(find.byKey(const Key('toeic-scene')), findsOneWidget);
      expect(find.text('(A)'), findsOneWidget); // Part 1: chưa in đáp án
      expect(media.spoken, contains('B. B 1'));
      for (var i = 0; i < 10; i++) {
        // Câu 1 và 2 chọn sai (A), còn lại chọn đúng (B).
        await tapAndSettle(tester, find.byKey(Key('toeic-opt-${i < 2 ? 0 : 1}')));
        expect(find.byKey(const Key('toeic-result')), findsOneWidget);
        await scrollAndTap(tester, find.byKey(const Key('toeic-next')));
      }
      expect(find.text('8 / 10 câu đúng'), findsOneWidget);
      expect(await AppDb.instance.attempts('toeic'), [(8, 10)]);
      final parts = await AppDb.instance.toeicPartStats();
      expect(parts[1], (0, 1));
      expect(parts[2], (1, 2));
      expect(parts[7], (2, 2));
      final ms = await AppDb.instance.mistakes(kind: 'sentence');
      expect(ms.length, 2);
      expect(ms.map((m) => m.fix), containsAll(['B 1', 'B 2']));
      expect((await AppDb.instance.recentStats(1)).single.toeic, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('đề trong ngày được lưu: mở lại không gọi AI', (tester) async {
      await Settings.instance.setToeicSet(AppDb.dayKey(DateTime.now()), jsonEncode(fakeToeicJson()));
      await Settings.instance.setToeicSet(AppDb.dayKey(DateTime.now()), jsonEncode(fakeToeicJson()));
      await pumpPage(tester, const ToeicMiniScreen());
      expect(gemini.toeicSets, 0);
      expect(find.text('1/10'), findsOneWidget);
    });

    testWidgets('lỗi key: hiện lỗi và nút thử lại', (tester) async {
      gemini.fail = true;
      await pumpPage(tester, const ToeicMiniScreen());
      expect(find.textContaining('API key không đúng'), findsOneWidget);
    });
  });
}
