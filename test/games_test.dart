import 'dart:math';

import 'package:english_app/main.dart';
import 'package:english_app/models.dart';
import 'package:english_app/screens/games/daily_word_game.dart';
import 'package:english_app/screens/games/game_common.dart';
import 'package:english_app/screens/games/listen_spell_game.dart';
import 'package:english_app/screens/games/sentence_game.dart';
import 'package:english_app/screens/games/speed_match_game.dart';
import 'package:english_app/services/daily.dart';
import 'package:english_app/services/db.dart';
import 'package:english_app/services/settings.dart';
import 'package:english_app/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> pumpGame(WidgetTester tester, Widget game) async {
  usePhoneSize(tester);
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: Builder(
      builder: (ctx) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => game)),
            child: const Text('mở'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('mở'));
  await tester.pumpAndSettle();
}

Future<Word> wordByText(bool Function(Word) test) async =>
    (await AppDb.instance.allWords()).firstWhere(test);

String textOf(WidgetTester tester, Key k) => (tester.widget<Text>(find.byKey(k))).data!;

/// Bấm các ô theo thứ tự chuỗi [parts] (mỗi ô chỉ bấm 1 lần).
Future<void> tapTiles(WidgetTester tester, String prefix, List<String> parts, {bool upper = false}) async {
  final used = <int>{};
  for (final p in parts) {
    var i = 0;
    while (true) {
      final f = find.byKey(Key('$prefix-$i'));
      expect(f, findsOneWidget, reason: 'không thấy ô "$p"');
      final t = tester.widget<Tile>(f).text;
      if (!used.contains(i) && t == (upper ? p.toUpperCase() : p)) break;
      i++;
    }
    used.add(i);
    await tester.ensureVisible(find.byKey(Key('$prefix-$i')));
    await tester.tap(find.byKey(Key('$prefix-$i')));
    await tester.pump();
  }
}

void main() {
  setUp(setUpApp);
  tearDown(tearDownApp);

  test('Chấm lượt đoán kiểu Wordle, kể cả chữ lặp', () {
    const c = LetterState.correct, p = LetterState.present, a = LetterState.absent;
    expect(scoreGuess('hotel', 'hotel'), [c, c, c, c, c]);
    expect(scoreGuess('leech', 'hotel'), [p, p, a, a, p]);
    expect(scoreGuess('eerie', 'hotel'), [p, a, a, a, a]);
  });

  test('Từ theo ngày: cố định trong ngày, đổi qua ngày', () async {
    final all = await AppDb.instance.allWords();
    final d1 = DateTime(2026, 12, 9), d2 = DateTime(2026, 12, 10);
    expect(Daily.puzzleWord(all, d1).id, Daily.puzzleWord(all, DateTime(2026, 12, 9, 23)).id);
    final days = {for (var i = 0; i < 10; i++) Daily.puzzleWord(all, d1.add(Duration(days: i))).id};
    expect(days.length, greaterThan(5));
    expect(Daily.wordOfDay(all, d1).id, isNot(Daily.wordOfDay(all, d2).id));
    expect(Daily.puzzleWord(all, d1, maxLen: 6).word.length, inInclusiveRange(4, 6));
  });

  testWidgets('Trang chủ mở được màn Trò chơi với 4 game', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const EnglishApp(openConfirm: false));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('home-games')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('home-games')));
    await tester.pumpAndSettle();
    for (final id in ['daily-word', 'speed-match', 'listen-spell', 'sentence']) {
      await tester.scrollUntilVisible(find.byKey(Key('game-$id')), 200,
          scrollable: find.byType(Scrollable).last);
      expect(find.byKey(Key('game-$id')), findsOneWidget);
    }
    expect(homeWidget.updates, greaterThan(0)); // widget được cập nhật khi vào trang chủ
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ghép nghĩa nhanh: đúng +10, sai trừ giờ, hết giờ lưu kỷ lục', (tester) async {
    await pumpGame(tester, SpeedMatchGame(random: Random(1)));
    final q = textOf(tester, const Key('sm-question'));
    final w = await wordByText((w) => w.word == q);
    expect(media.spoken, contains(q));
    await tester.tap(find.text(w.meaningVi));
    await tester.pump(const Duration(milliseconds: 400));
    expect(textOf(tester, const Key('hud-left')), startsWith('10 điểm'));
    // Chọn sai: bị trừ 3 giây
    final q2 = textOf(tester, const Key('sm-question'));
    final w2 = await wordByText((w) => w.word == q2);
    final before = textOf(tester, const Key('hud-right'));
    for (var k = 0; k < 4; k++) {
      final opt = find.descendant(of: find.byKey(Key('sm-opt-$k')), matching: find.byType(Text));
      if (tester.widget<Text>(opt).data != w2.meaningVi) {
        await tester.tap(find.byKey(Key('sm-opt-$k')));
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 800));
    expect(textOf(tester, const Key('hud-right')), isNot(before));
    // Hết giờ
    await tester.pump(const Duration(seconds: 80));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('game-score')), findsOneWidget);
    expect(Settings.instance.bestScore(SpeedMatchGame.id), 10);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nghe và ghép chữ: bấm đúng chữ thì được điểm', (tester) async {
    await pumpGame(tester, ListenSpellGame(random: Random(2)));
    final word = media.spoken.last;
    expect(find.byKey(const Key('ls-hint')), findsOneWidget); // người mới thấy nghĩa
    await tapTiles(tester, 'ls-tile', word.split(''), upper: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(textOf(tester, const Key('ls-result')), startsWith('✅'));
    await tester.pump(const Duration(seconds: 1));
    expect(textOf(tester, const Key('hud-left')), '15 điểm');
    expect(textOf(tester, const Key('hud-right')), 'Từ 2/10');
    // Xoá chữ cuối
    final w2 = media.spoken.last;
    await tapTiles(tester, 'ls-tile', [w2[0]], upper: true);
    await tester.tap(find.byKey(const Key('ls-undo')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Xếp câu: xếp đúng câu ví dụ thì được điểm, sai thì hiện câu đúng', (tester) async {
    await pumpGame(tester, SentenceGame(random: Random(3)));
    var clue = textOf(tester, const Key('sg-clue')).substring(5); // bỏ "🇻🇳 "
    var w = await wordByText((w) => w.exampleVi == clue);
    await tapTiles(tester, 'sg-tile', SentenceGame.tokens(w.exampleEn));
    expect(textOf(tester, const Key('sg-result')), '✅ Chính xác!');
    await tester.pump(const Duration(milliseconds: 1300));
    expect(textOf(tester, const Key('hud-right')), 'Câu 2/8');
    // Câu 2: xếp ngược -> sai
    clue = textOf(tester, const Key('sg-clue')).substring(5);
    w = await wordByText((w) => w.exampleVi == clue);
    await tapTiles(tester, 'sg-tile', SentenceGame.tokens(w.exampleEn).reversed.toList());
    expect(textOf(tester, const Key('sg-result')), contains('Câu đúng'));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Từ bí ẩn: đoán sai 3 lần hiện nghĩa, đoán đúng thì thắng, lưu lại', (tester) async {
    final day = DateTime(2026, 12, 9);
    final all = await AppDb.instance.allWords();
    final answer = Daily.puzzleWord(all, day, maxLen: 6);
    await pumpGame(tester, DailyWordGame(today: day));
    expect(textOf(tester, const Key('dw-hint')), isNot(contains(answer.meaningVi)));
    Future<void> guess(String g) async {
      for (final c in g.split('')) {
        await tester.tap(find.byKey(Key('dw-key-$c')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('dw-enter')));
      await tester.pumpAndSettle();
    }

    final wrong = 'zzzzzzzz'.substring(0, answer.word.length);
    // Chưa đủ chữ: không tính lượt
    await tester.tap(find.byKey(const Key('dw-key-z')));
    await tester.tap(find.byKey(const Key('dw-enter')));
    await tester.pumpAndSettle();
    expect(Settings.instance.dailyGuesses(Daily.dayKey(day)), isEmpty);
    expect(find.byKey(const Key('dw-msg')), findsOneWidget);
    await tester.tap(find.byKey(const Key('dw-back')));
    for (var i = 0; i < 3; i++) {
      await guess(wrong);
    }
    expect(textOf(tester, const Key('dw-hint')), contains(answer.meaningVi));
    await guess(answer.word);
    expect(find.byKey(const Key('dw-result')), findsOneWidget);
    expect(find.textContaining('sau 4 lượt'), findsOneWidget);
    expect(Settings.instance.dailyGuesses(Daily.dayKey(day)).length, 4);
    expect(Settings.instance.bestScore(DailyWordGame.id), 30);
    // Mở lại trong ngày: giữ nguyên kết quả
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dw-result')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
