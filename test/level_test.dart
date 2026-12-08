import 'package:english_app/services/level.dart';
import 'package:english_app/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  setUp(setUpApp);
  tearDown(tearDownApp);

  test('Quy đổi TOEIC sang CEFR', () {
    expect(Level.cefrOf(150), 'A1');
    expect(Level.cefrOf(350), 'A2');
    expect(Level.cefrOf(600), 'B1');
    expect(Level.cefrOf(800), 'B2');
    expect(Level.cefrOf(950), 'C1');
  });

  test('Các chặng nối liền từ điểm bắt đầu tới mục tiêu, mỗi chặng <= 150 điểm', () {
    for (final start in Level.startOptions.map((o) => o.score)) {
      for (final target in Level.targetOptions.map((o) => o.score).where((t) => t > start)) {
        final st = Level(start, target).stages;
        expect(st.first.from, start);
        expect(st.last.to, target);
        for (var i = 0; i < st.length; i++) {
          expect(st[i].to - st[i].from, inInclusiveRange(1, 150));
          expect(st[i].weeks, greaterThan(0));
          if (i > 0) expect(st[i].from, st[i - 1].to);
        }
      }
    }
  });

  test('Lộ trình đổi theo trình độ: người mới học nhẹ hơn, bài ngắn hơn', () {
    const beginner = Level(150, 450);
    const good = Level(800, 950);
    expect(beginner.newWordsPerDay, lessThan(good.newWordsPerDay));
    expect(beginner.passageWords.$2, lessThan(good.passageWords.$1));
    expect(beginner.essayWords.$2, lessThan(good.essayWords.$2));
    expect(beginner.questionCount, lessThan(good.questionCount));
    expect(beginner.dailyPlan.first.$1, 'Từ vựng');
    expect(good.dailyPlan.first.$1, 'Đọc');
    for (final l in [beginner, good]) {
      expect(l.dailyPlan.fold(0, (a, p) => a + p.$2), 60);
    }
    expect(Level(350, 950).totalWeeks, greaterThan(Level(350, 600).totalWeeks));
  });

  test('Lên chặng thì độ khó tăng theo', () async {
    await Settings.instance.setLevel(150, 750);
    expect(Level.current.cefr, 'A1');
    await Settings.instance.setStageIndex(Level.current.stages.length - 1);
    expect(Level.current.cefr, isNot('A1'));
    expect(Level.current.aiDescription, contains('TOEIC 750'));
  });
}
