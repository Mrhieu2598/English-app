import 'dart:async';
import 'dart:typed_data';

import 'package:english_app/models.dart';
import 'package:english_app/services/db.dart';
import 'package:english_app/services/gemini_service.dart';
import 'package:english_app/services/level.dart';
import 'package:english_app/services/live_service.dart';
import 'package:english_app/services/media_service.dart';
import 'package:english_app/services/reminder_service.dart';
import 'package:english_app/services/settings.dart';
import 'package:english_app/services/speech_service.dart';
import 'package:english_app/services/voice_recorder.dart';
import 'package:english_app/services/widget_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class FakeMedia extends MediaService {
  final spoken = <String>[];
  @override
  Future<void> init() async {}
  @override
  Future<void> ensureMedia(Word w) async => w.ipa ??= '/test/';
  @override
  Future<void> playWord(Word w) async => spoken.add(w.word);
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<bool> speakAndWait(String text, {double rate = 0.42}) async {
    spoken.add(text);
    return true;
  }

  @override
  Future<void> stop() async {}
}

class FakeSpeech extends SpeechService {
  String nextText = 'office';
  @override
  Future<bool> init() async => true;
  @override
  bool get isListening => false;
  @override
  Future<bool> listen({required void Function(String text, bool isFinal) onText}) async {
    onText(nextText, true);
    return true;
  }

  @override
  Future<void> stop() async {}
}

class FakeReminder extends ReminderService {
  int rescheduled = 0;
  @override
  Future<void> init(void Function(String? payload) onTap) async {}
  @override
  Future<bool> launchedFromNotification() async => false;
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<int> reschedule() async {
    rescheduled++;
    scheduledCount.value = 200;
    return 200;
  }

  @override
  Future<void> testNow() async {}
}

class FakeGemini extends GeminiService {
  final chats = <List<ChatMessage>>[];
  bool fail = false;
  @override
  Future<ChatMessage> chat({
    required String scenario,
    required List<ChatMessage> history,
    required List<String> learnedWords,
  }) async {
    chats.add(List.of(history));
    if (fail) throw GeminiException('Gemini API key không đúng.');
    final userTurns = history.where((m) => m.role == 'user').length;
    return ChatMessage(
      'ai',
      userTurns == 1 ? 'Hello! What is your name?' : 'Nice to meet you! Where are you from?',
      userTurns == 1 ? null : 'My name is Hieu. (Viết hoa tên riêng)',
    );
  }

  @override
  Future<Map<String, dynamic>> gradeWriting({
    required String task,
    required List<String> requiredWords,
    required String answer,
  }) async =>
      {
        'score': 8,
        'comment': 'Tốt lắm!',
        'errors': ['Thiếu mạo từ "a"'],
        'corrected': answer,
      };

  final pronounced = <String>[];
  @override
  Future<Map<String, dynamic>> checkPronunciation({
    required String word,
    required Uint8List wav,
  }) async {
    pronounced.add(word);
    return {'heard': 'ofis', 'correct': false, 'score': 6, 'tip': 'Nhấn âm đầu: OF-fice.'};
  }

  final passageKinds = <String>[];
  Level? passageLevel;
  @override
  Future<Passage> makePassage({
    required String kind,
    required Level level,
    required List<String> learnedWords,
  }) async {
    if (fail) throw GeminiException('Gemini API key không đúng.');
    passageKinds.add(kind);
    passageLevel = level;
    return Passage.fromJson({
      'title': kind == 'listening' ? 'Office Announcement' : 'Email from HR',
      'text': 'Good morning everyone. The meeting starts at nine. Please bring your laptop!',
      'translationVi': 'Chào buổi sáng mọi người.',
      'questions': [
        {
          'q': 'When does the meeting start?',
          'options': ['At eight', 'At nine', 'At ten', 'At noon'],
          'answer': 1,
          'explainVi': 'Câu "starts at nine".'
        },
        {
          'q': 'What should people bring?',
          'options': ['A pen', 'Lunch', 'A laptop', 'Nothing'],
          'answer': 2,
          'explainVi': 'Câu "bring your laptop".'
        },
      ],
      'vocab': [
        {'word': 'announcement', 'meaningVi': 'thông báo'}
      ],
    });
  }

  @override
  Future<EssayTask> makeEssayTask(Level level) async => EssayTask(
        task: 'Write an email to your manager asking for a day off.',
        taskVi: 'Viết email xin nghỉ một ngày.',
        email: '',
        hintsVi: ['Lý do', 'Ngày nghỉ'],
        minWords: level.essayWords.$1,
        maxWords: level.essayWords.$2,
      );

  String? essay;
  @override
  Future<Map<String, dynamic>> gradeEssay({
    required EssayTask task,
    required String answer,
    required Level level,
  }) async {
    essay = answer;
    return {
      'score': 7,
      'levelEstimate': 'A2',
      'comment': 'Bài viết rõ ý.',
      'strengths': ['Đủ ý'],
      'errors': [
        {'original': 'I want rest', 'fix': 'I would like to take a day off', 'why': 'Lịch sự hơn.'}
      ],
      'improved': 'Dear Mr. Smith, I would like to take a day off on Friday.',
    };
  }

  List<ChatMessage>? reviewed;
  String? reviewMission;
  @override
  Future<Map<String, dynamic>> reviewConversation(List<ChatMessage> transcript, {String? mission}) async {
    reviewed = List.of(transcript);
    reviewMission = mission;
    return {
      'summary': 'Bạn nói khá tốt.',
      'items': [
        {'said': 'I from Hanoi', 'better': 'I am from Hanoi.', 'why': 'Thiếu động từ "am".'}
      ],
      'scores': {'fluency': 7, 'grammar': 6, 'vocabulary': 7, 'task': 8},
      'phrases': [
        {'en': 'Nice to meet you.', 'vi': 'Rất vui được gặp bạn.'}
      ],
    };
  }

  final shadowed = <String>[];
  int shadowAccuracy = 60;
  @override
  Future<Map<String, dynamic>> gradeShadowing({required String sentence, required Uint8List wav}) async {
    shadowed.add(sentence);
    final words = sentence.split(' ');
    return {
      'heard': words.skip(1).join(' '),
      'accuracy': shadowAccuracy,
      'fluency': 7,
      'intonation': 6,
      'speed': 'slow',
      'missed': [words.first],
      'tip': 'Nhấn mạnh từ đầu câu.',
    };
  }

  int toeicSets = 0;
  @override
  Future<List<ToeicItem>> makeToeicSet({required Level level, required List<String> learnedWords}) async {
    if (fail) throw GeminiException('Gemini API key không đúng.');
    toeicSets++;
    return ToeicItem.listFromJson(fakeToeicJson());
  }
}

/// Phiên live giả: test tự đẩy chữ và trạng thái.
class FakeLiveSession extends LiveSession {
  final ctrl = StreamController<LiveText>.broadcast();
  String? prompt;
  bool stopped = false;
  String? failWith;
  @override
  Stream<LiveText> get texts => ctrl.stream;
  @override
  Future<void> start({required String systemPrompt}) async {
    prompt = systemPrompt;
    if (failWith != null) {
      error = failWith;
      state.value = LiveState.error;
      return;
    }
    state.value = LiveState.listening;
  }

  void say(String role, String text, {bool append = false}) =>
      ctrl.add(LiveText(role, text, append));

  @override
  Future<void> stop() async {
    stopped = true;
    if (state.value != LiveState.error) state.value = LiveState.ended;
  }

  @override
  Future<void> dispose() => stop();
}

class FakeWidget extends WidgetService {
  int updates = 0;
  int pins = 0;
  @override
  Future<void> update() async => updates++;
  @override
  Future<void> listen(void Function(String word) onSpeak) async {}
  @override
  Future<bool> requestPin() async {
    pins++;
    return true;
  }
}

class FakeRecorder extends VoiceRecorder {
  int started = 0;
  @override
  Future<bool> start() async {
    started++;
    return true;
  }

  @override
  Future<Uint8List?> stop() async => Uint8List(4000);
  @override
  Future<void> cancel() async {}
}

late FakeMedia media;
late FakeSpeech speech;
late FakeReminder reminder;
late FakeGemini gemini;
late FakeRecorder recorder;
late FakeWidget homeWidget;
FakeLiveSession? lastLive;
String? liveFailWith;

/// Khởi tạo app với dữ liệu sạch và các dịch vụ giả.
Future<void> setUpApp() async {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Bangkok'));
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  SharedPreferences.setMockInitialValues({});
  Settings.fakeSecure = {};
  await Settings.instance.load();
  await AppDb.instance.open(path: inMemoryDatabasePath);
  MediaService.instance = media = FakeMedia();
  SpeechService.instance = speech = FakeSpeech();
  ReminderService.instance = reminder = FakeReminder();
  GeminiService.instance = gemini = FakeGemini();
  VoiceRecorder.instance = recorder = FakeRecorder();
  WidgetService.instance = homeWidget = FakeWidget();
  lastLive = null;
  liveFailWith = null;
  LiveSession.create = () => lastLive = FakeLiveSession()..failWith = liveFailWith;
  // Mặc định test dùng chế độ bấm-để-nói; test live tự đổi sang 'live'.
  await Settings.instance.setChatMode('push');
}

Future<void> tearDownApp() => AppDb.instance.close();

/// Kích thước màn hình điện thoại thường (392 x 851 dp).
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

/// Đề TOEIC mini giả: 10 câu Part 1-7, đáp án đúng luôn là [answer].
List<dynamic> fakeToeicJson({int answer = 1}) => [
      for (final p in [1, 2, 2, 3, 4, 5, 5, 6, 7, 7])
        {
          'part': p,
          'scene': p == 1 ? '👩‍💼💻 - Một người phụ nữ trong văn phòng' : '',
          'audio': p == 2
              ? 'Where is the meeting room?'
              : p == 3
                  ? 'Man: Is the report ready?\nWoman: Yes, I sent it this morning.'
                  : p == 4
                      ? 'Attention please. The store will close in ten minutes.'
                      : '',
          'passage': p == 6 ? 'Dear staff, the office will be _____ on Monday.' : p == 7 ? 'SALE! 50% off all shoes this weekend.' : '',
          'question': p == 5 ? 'She _____ to work by bus every day. (part $p)' : 'Question of part $p?',
          'options': p == 2 ? ['A $p', 'B $p', 'C $p'] : ['A $p', 'B $p', 'C $p', 'D $p'],
          'answer': answer,
          'explainVi': 'Giải thích part $p.',
        }
    ];
