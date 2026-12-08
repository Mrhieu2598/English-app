import 'settings.dart';

/// Một mức điểm TOEIC (Listening + Reading) cho người dùng chọn.
class ScoreOption {
  final int score;
  final String label;
  final String hint;
  const ScoreOption(this.score, this.label, this.hint);
}

/// Một chặng trong lộ trình: từ điểm [from] lên [to].
class Stage {
  final int from, to;
  final String cefr;
  final String name;
  final String focus; // học gì trong chặng này (tiếng Việt)
  final int weeks; // ước tính với 1 tiếng mỗi ngày
  const Stage(this.from, this.to, this.cefr, this.name, this.focus, this.weeks);
}

/// Kế hoạch 1 buổi học: (tên phần, số phút).
typedef DailyPart = (String, int);

/// Trình độ bắt đầu, mục tiêu và lộ trình học suy ra từ hai con số đó.
class Level {
  final int start;
  final int target;
  const Level(this.start, this.target);

  static const startOptions = [
    ScoreOption(150, 'Mới bắt đầu', 'Dưới 250 · biết rất ít từ'),
    ScoreOption(350, '250 – 450', 'Hiểu câu ngắn, từ cơ bản'),
    ScoreOption(500, '450 – 600', 'Đọc được email đơn giản'),
    ScoreOption(650, '600 – 750', 'Nghe hiểu ý chính'),
    ScoreOption(800, '750 – 850', 'Khá, cần luyện đề khó'),
  ];
  static const targetOptions = [
    ScoreOption(450, '450+', 'Đủ giao tiếp cơ bản'),
    ScoreOption(600, '600+', 'Yêu cầu nhiều công ty'),
    ScoreOption(750, '750+', 'Làm việc với tiếng Anh'),
    ScoreOption(850, '850+', 'Thành thạo'),
    ScoreOption(950, '950+', 'Gần tuyệt đối'),
  ];

  static Level get current =>
      Level(Settings.instance.toeicStart, Settings.instance.toeicTarget);

  /// Bảng quy đổi TOEIC L+R sang CEFR (theo ETS, làm tròn).
  static String cefrOf(int score) {
    if (score < 225) return 'A1';
    if (score < 550) return 'A2';
    if (score < 785) return 'B1';
    if (score < 945) return 'B2';
    return 'C1';
  }

  /// Các chặng, mỗi chặng ~100-150 điểm, ~50 giờ học mỗi 100 điểm.
  List<Stage> get stages {
    final goal = target > start ? target : start + 100;
    final gap = goal - start;
    final n = (gap / 150).ceil();
    int at(int i) => i == n ? goal : start + (gap * i / n / 5).round() * 5;
    return [
      for (var i = 0; i < n; i++)
        Stage(
          at(i),
          at(i + 1),
          cefrOf(at(i)),
          _name(at(i)),
          _focus(at(i)),
          ((at(i + 1) - at(i)) / 100 * 7).ceil(),
        ),
    ];
  }

  int get totalWeeks => stages.fold(0, (a, s) => a + s.weeks);

  Stage stageAt(int i) {
    final s = stages;
    return s[i.clamp(0, s.length - 1)];
  }

  /// Chặng đang học (người dùng bấm "Xong chặng" để lên chặng sau).
  Stage get currentStage => stageAt(Settings.instance.stageIndex);

  /// Độ khó cho các bài AI tạo ra theo chặng hiện tại.
  String get cefr => currentStage.cefr;

  int get newWordsPerDay => switch (cefrOf(start)) {
    'A1' => 8,
    'A2' => 10,
    'B1' => 12,
    _ => 15,
  };

  /// Độ dài đoạn văn nghe/đọc (số từ) theo trình độ.
  (int, int) get passageWords => switch (cefr) {
    'A1' => (70, 100),
    'A2' => (110, 150),
    'B1' => (160, 220),
    'B2' => (230, 300),
    _ => (280, 350),
  };

  int get questionCount => switch (cefr) {
    'A1' => 3,
    'A2' => 4,
    _ => 5,
  };

  /// Số từ cần viết cho bài viết đoạn văn.
  (int, int) get essayWords => switch (cefr) {
    'A1' => (40, 70),
    'A2' => (70, 110),
    'B1' => (120, 170),
    'B2' => (170, 230),
    _ => (230, 300),
  };

  /// Một buổi 60 phút: trình độ thấp nặng từ vựng + nghe,
  /// trình độ cao nặng đọc hiểu + viết (giống đề TOEIC Part 7).
  List<DailyPart> get dailyPlan => switch (cefr) {
    'A1' => const [
      ('Từ vựng', 25),
      ('Nghe', 15),
      ('Nói với AI', 10),
      ('Đọc', 5),
      ('Viết', 5),
    ],
    'A2' => const [
      ('Từ vựng', 20),
      ('Nghe', 15),
      ('Nói với AI', 10),
      ('Đọc', 10),
      ('Viết', 5),
    ],
    'B1' => const [
      ('Từ vựng', 15),
      ('Nghe', 15),
      ('Đọc', 15),
      ('Nói với AI', 10),
      ('Viết', 5),
    ],
    _ => const [
      ('Đọc', 20),
      ('Nghe', 15),
      ('Từ vựng', 10),
      ('Viết', 10),
      ('Nói với AI', 5),
    ],
  };

  /// Mô tả trình độ cho AI (dùng trong prompt).
  String get aiDescription =>
      'a Vietnamese learner at CEFR $cefr level (TOEIC about ${currentStage.from}), '
      'aiming for TOEIC $target';

  static String _name(int from) {
    if (from < 225) return 'Nền tảng';
    if (from < 400) return 'Cơ bản';
    if (from < 550) return 'Tiền trung cấp';
    if (from < 700) return 'Trung cấp';
    if (from < 850) return 'Khá';
    return 'Nâng cao';
  }

  static String _focus(int from) {
    if (from < 225) {
      return 'Phát âm, 1000 từ thông dụng, câu đơn. Nghe đoạn ngắn, chậm.';
    }
    if (from < 400) {
      return 'Từ vựng văn phòng, thì hiện tại / quá khứ. Nghe Part 1-2, đọc email ngắn.';
    }
    if (from < 550) {
      return 'Từ loại, giới từ, câu hỏi Wh-. Nghe hội thoại Part 3, đọc thông báo.';
    }
    if (from < 700) {
      return 'Ngữ pháp Part 5-6, đọc lướt tìm ý. Nghe bài nói Part 4, viết email.';
    }
    if (from < 850) {
      return 'Đọc đoạn kép Part 7 nhanh, bẫy paraphrase, viết đoạn nêu ý kiến.';
    }
    return 'Đề full tốc độ thật, từ vựng học thuật, sửa lỗi nhỏ trong nghe và đọc.';
  }
}
