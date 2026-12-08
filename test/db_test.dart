import 'package:english_app/services/db.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpApp);
  tearDown(tearDownApp);

  test('nạp đủ 100 từ, 10 chủ đề, mỗi chủ đề 10 từ', () async {
    final db = AppDb.instance;
    expect((await db.topics()).length, 10);
    expect(await db.countNew(), 100);
    for (final t in await db.topics()) {
      expect((await db.wordsInTopic(t)).length, 10, reason: t);
    }
  });

  test('ôn tập ngắt quãng: nhớ thì giãn 1-3-7-14 ngày, quên thì ôn lại sau 10 phút', () async {
    final db = AppDb.instance;
    final w = (await db.newWords(1)).single;
    await db.recordAnswer(w, true);
    expect(w.intervalDays, 1);
    await db.recordAnswer(w, true);
    expect(w.intervalDays, 3);
    await db.recordAnswer(w, true);
    expect(w.intervalDays, 7);
    await db.recordAnswer(w, true);
    expect(w.intervalDays, 14);
    expect(w.status, 'known');
    await db.recordAnswer(w, false);
    expect(w.intervalDays, 0);
    expect(w.due!.difference(DateTime.now()).inMinutes, inInclusiveRange(9, 10));
    expect(await db.countLearned(), 1);
    expect(await db.countNew(), 99);
  });

  test('từ quên đến hạn ôn ngay sau 10 phút, từ nhớ thì không', () async {
    final db = AppDb.instance;
    final ws = await db.newWords(2);
    await db.recordAnswer(ws[0], true);
    await db.recordAnswer(ws[1], false);
    expect(await db.countDue(), 0);
  });

  test('chuỗi ngày học', () async {
    final db = AppDb.instance;
    expect(await db.streak(), 0);
    expect(await db.confirmedOn(DateTime.now()), isFalse);
    await db.confirmStudy();
    expect(await db.confirmedOn(DateTime.now()), isTrue);
    expect(await db.streak(), 1);
  });

  test('tiến độ chủ đề đếm từ đã học', () async {
    final db = AppDb.instance;
    final t = (await db.topics()).first;
    final ws = await db.wordsInTopic(t);
    await db.recordAnswer(ws[0], true);
    await db.recordAnswer(ws[1], false);
    expect((await db.topicProgress())[t], (2, 10));
  });
}
