// Chụp ảnh giao diện các màn hình chính vào thư mục screenshots/.
// Chạy: flutter test test/screenshots_test.dart --update-goldens
// (Bỏ qua khi chạy test thường, vì ảnh phụ thuộc font của từng máy.)
import 'dart:io';
import 'dart:math';

import 'package:english_app/main.dart';
import 'package:english_app/screens/listening_test_screen.dart';
import 'package:english_app/screens/essay_screen.dart';
import 'package:english_app/screens/games/daily_word_game.dart';
import 'package:english_app/screens/games/games_screen.dart';
import 'package:english_app/screens/games/listen_spell_game.dart';
import 'package:english_app/screens/games/sentence_game.dart';
import 'package:english_app/screens/games/speed_match_game.dart';
import 'package:english_app/screens/level_screen.dart';
import 'package:english_app/screens/passage_screen.dart';
import 'package:english_app/screens/roadmap_screen.dart';
import 'package:english_app/screens/learn_screen.dart';
import 'package:english_app/screens/mistakes_screen.dart';
import 'package:english_app/screens/progress_screen.dart';
import 'package:english_app/screens/shadowing_screen.dart';
import 'package:english_app/screens/toeic_mini_screen.dart';
import 'package:english_app/services/db.dart';
import 'package:english_app/services/settings.dart';
import 'package:english_app/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final _skip = !autoUpdateGoldenFiles;

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../screenshots/$name.png'));
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUp(setUpApp);
  tearDown(tearDownApp);

  testWidgets('chụp màn hình', skip: _skip, (tester) async {
    usePhoneSize(tester);
    for (final w in (await AppDb.instance.newWords(23)).take(23)) {
      await AppDb.instance.recordAnswer(w, w.id % 4 != 0);
    }
    await AppDb.instance.confirmStudy();
    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await shot(tester, '1-trang-chu');

    await tap(tester, find.text('Từ vựng'));
    await shot(tester, '2-chu-de');

    await tap(tester, find.byKey(const Key('topic-2')));
    await tap(tester, find.byKey(const Key('show-meaning')));
    await shot(tester, '3-the-tu');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.text('Nói'));
    await shot(tester, '4-tinh-huong');
    await tap(tester, find.byKey(const Key('scenario-0')));
    await tester.enterText(find.byKey(const Key('chat-input')), 'my name is hieu');
    await tap(tester, find.byKey(const Key('chat-send')));
    await tester.enterText(find.byKey(const Key('chat-input')), '');
    await shot(tester, '5-noi-voi-ai');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.text('Test'));
    await shot(tester, '6-bai-test');

    await tap(tester, find.text('Cài đặt'));
    await shot(tester, '8-cai-dat');
  });

  testWidgets('chụp màn hình listening và xác nhận', skip: _skip, (tester) async {
    usePhoneSize(tester);
    for (final w in await AppDb.instance.newWords(12)) {
      await AppDb.instance.recordAnswer(w, true);
    }
    final pool = await AppDb.instance.learnedWords();
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        debugShowCheckedModeBanner: false,
        home: ListeningTestScreen(pool: pool, random: Random(5))));
    await tester.pumpAndSettle();
    final choice = find.byKey(const Key('choice-0'));
    if (choice.evaluate().isNotEmpty) {
      await tap(tester, choice);
    } else {
      await tester.enterText(find.byKey(const Key('listen-input')), pool[0].word);
      await tap(tester, find.byKey(const Key('listen-check')));
    }
    await shot(tester, '7-listening');

    await tester.pumpWidget(const EnglishApp(openConfirm: true));
    await shot(tester, '0-nhac-hoc');
  });

  testWidgets('chụp màn hình trình độ, lộ trình, đoạn văn, bài viết', skip: _skip, (tester) async {
    usePhoneSize(tester);
    Future<void> show(Widget w) async {
      await tester.pumpWidget(MaterialApp(
          theme: buildTheme(), debugShowCheckedModeBanner: false, home: w));
      await tester.pumpAndSettle();
    }

    await show(const LevelScreen());
    await shot(tester, '9-trinh-do');
    await Settings.instance.setLevel(350, 750);
    await show(const RoadmapScreen());
    await shot(tester, '10-lo-trinh');
    await show(const PassageScreen(kind: 'listening'));
    await shot(tester, '11-nghe-doan-van');
    await show(const PassageScreen(kind: 'reading'));
    await tap(tester, find.byKey(const Key('pq-0-1')));
    await tap(tester, find.byKey(const Key('pq-1-0')));
    await tap(tester, find.byKey(const Key('passage-submit')));
    await shot(tester, '12-doc-doan-van');
    await show(const EssayScreen());
    await tester.enterText(find.byKey(const Key('essay-input')),
        'Dear Mr. Smith, I want rest on Friday because I am sick. Thank you very much.');
    await tap(tester, find.byKey(const Key('essay-submit')));
    await shot(tester, '13-viet-doan-van');
    // Trang chủ có lộ trình
    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await shot(tester, '1b-trang-chu-lo-trinh');
  });

  testWidgets('chụp màn hình trò chơi', skip: _skip, (tester) async {
    usePhoneSize(tester);
    Future<void> show(Widget w) async {
      await tester.pumpWidget(MaterialApp(
          theme: buildTheme(), debugShowCheckedModeBanner: false, home: w));
      await tester.pump(const Duration(milliseconds: 500));
    }

    await show(const GamesScreen());
    await shot(tester, '14-tro-choi');
    await show(SpeedMatchGame(random: Random(4)));
    await tester.tap(find.byKey(const Key('sm-opt-0')));
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../screenshots/15-ghep-nghia.png'));
    await tester.pump(const Duration(seconds: 2));
    await show(ListenSpellGame(random: Random(4)));
    await tester.tap(find.byKey(const Key('ls-tile-0')));
    await tester.tap(find.byKey(const Key('ls-tile-1')));
    await tester.pump();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../screenshots/16-nghe-ghep-chu.png'));
    await show(SentenceGame(random: Random(4)));
    await tester.tap(find.byKey(const Key('sg-tile-0')));
    await tester.tap(find.byKey(const Key('sg-tile-1')));
    await tester.pump();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../screenshots/17-xep-cau.png'));
    await show(DailyWordGame(today: DateTime(2026, 12, 9)));
    for (final g in ['bell', 'hill']) {
      for (final c in g.split('')) {
        await tester.tap(find.byKey(Key('dw-key-$c')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('dw-enter')));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../screenshots/18-tu-bi-an.png'));
  });

  testWidgets('chụp màn hình tính năng mới', skip: _skip, (tester) async {
    usePhoneSize(tester);
    Settings.fakeSecure!['geminiKey'] = 'k';
    await Settings.instance.setLevel(350, 750);
    Future<void> show(Widget w) async {
      await tester.pumpWidget(MaterialApp(
          theme: buildTheme(), debugShowCheckedModeBanner: false, home: w));
      await tester.pumpAndSettle();
    }

    final db = AppDb.instance;
    final ws = await db.newWords(30);
    for (final w in ws) {
      await db.recordAnswer(w, w.id % 5 != 0);
    }
    final now = DateTime.now();
    for (var d = 0; d < 7; d++) {
      final day = now.subtract(Duration(days: d));
      await db.bumpStat('seconds', by: [1500, 2400, 900, 0, 3000, 1800, 2700][d] , day: day);
      await db.bumpStat('new_words', by: [10, 8, 0, 0, 10, 6, 5][d], day: day);
    }
    await db.bumpStat('speaking');
    await db.addWordMistake(ws[3], 'test');
    await db.addWordMistake(ws[7], 'game');
    await db.addSentenceMistake('I from Hanoi', 'I am from Hanoi.', 'roleplay', note: 'Thiếu động từ "am".');
    await db.addSentenceMistake('my name is hieu', 'My name is Hieu.', 'chat', note: 'Viết hoa tên riêng.');

    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('home-goals')), 300,
        scrollable: find.byType(Scrollable).first);
    await shot(tester, '19-luyen-them');

    await show(const ProgressScreen());
    await tester.pump(const Duration(seconds: 5));
    await shot(tester, '20-tien-do');
    await tester.scrollUntilVisible(find.byKey(const Key('badges')), 300,
        scrollable: find.byType(Scrollable).first);
    await shot(tester, '21-huy-hieu');

    await show(const MistakesScreen());
    await shot(tester, '22-so-loi-sai');

    final review = (await db.allWords()).where((w) => w.isLearned).take(5).toList();
    await show(LearnScreen(title: 'Ôn tập', words: review));
    await tap(tester, find.byKey(const Key('show-meaning')));
    await shot(tester, '23-on-tap-4-muc');

    await show(ShadowingScreen(sentences: ws.take(5).toList()));
    await tap(tester, find.byKey(const Key('shadow-speak')));
    await tap(tester, find.byKey(const Key('shadow-speak')));
    await shot(tester, '24-shadowing');

    await show(const ToeicMiniScreen());
    await shot(tester, '25-toeic-part1');
    for (var i = 0; i < 3; i++) {
      await tap(tester, find.byKey(const Key('toeic-opt-1')));
      await tap(tester, find.byKey(const Key('toeic-next')));
    }
    await tap(tester, find.byKey(const Key('toeic-opt-0')));
    await shot(tester, '26-toeic-part3');

    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Nói'));
    await tester.scrollUntilVisible(find.byKey(const Key('scenario-2')), 300,
        scrollable: find.byType(Scrollable).last);
    await tap(tester, find.byKey(const Key('scenario-2')));
    await tester.enterText(find.byKey(const Key('chat-input')), 'I want pho');
    await tap(tester, find.byKey(const Key('chat-send')));
    await tester.enterText(find.byKey(const Key('chat-input')), '');
    await shot(tester, '27-dong-vai');
    await tap(tester, find.byKey(const Key('chat-end')));
    await shot(tester, '28-nhan-xet-dong-vai');
  });
}

// Tránh cảnh báo import không dùng khi skip.
// ignore: unused_element
final _unused = Directory.current;
