import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'package:toeic_app/screens/test_screen.dart';
import 'package:toeic_app/ui/toeic_theme.dart';
import 'auth_feedback_test.dart' show MemoryStorage;
import 'resume_attempt_test.dart' show AttemptApi, SilentPlayer;

class MiniTestApi extends AttemptApi {
  final Duration delay;
  Map<String, dynamic>? lastStartBody;
  String? lastStartPath;
  MiniTestApi({this.delay = Duration.zero});

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/tests') {
      return [
        {
          'test_id': 99,
          'test_name': 'Mini Test 1 - Luyện tổng hợp 7 Part',
          'description': 'Đề thi thử rút gọn 7 Part',
          'test_type': 'mini_test',
          'total_questions': 51,
          'time_limit': 35,
          'parts': [1, 2, 3, 4, 5, 6, 7],
        },
        {
          'test_id': 100,
          'test_name': 'Part 5 - Test 1',
          'description': 'Luyện Part 5',
          'test_type': 'practice',
          'total_questions': 30,
          'time_limit': 15,
          'parts': [5],
        },
      ];
    }
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return super.get(path, queryParameters: queryParameters);
  }

  @override
  Future<dynamic> post(String path, Map<String, dynamic> data) async {
    if (path == '/tests/99/attempt' || path == '/tests/100/attempt') {
      lastStartPath = path;
      lastStartBody = Map<String, dynamic>.from(data);
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return {
        'attempt_id': 42,
        'questions': [
          {
            'question_id': 1,
            'part_number': 2,
            'question_text': 'Mini question',
            'choices': [
              {'choice_label': 'A', 'choice_text': 'First'},
              {'choice_label': 'B', 'choice_text': 'Second'},
              {'choice_label': 'C', 'choice_text': 'Third'},
            ],
          },
        ],
      };
    }
    return super.post(path, data);
  }
}

void main() {
  tearDown(() => Get.reset());

  testWidgets('Tapping Mini Test starts the full 7-part mini test directly', (
    tester,
  ) async {
    final storage = MemoryStorage();
    storage.values['user'] = {'user_id': 7};
    final api = MiniTestApi(delay: const Duration(milliseconds: 30));
    final controller = Get.put(
      TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme: toeicTheme(),
        initialRoute: '/test',
        getPages: [GetPage(name: '/test', page: () => const TestScreen())],
      ),
    );
    await tester.pumpAndSettle();

    final startBtn = find.text('Bắt đầu làm bài');
    expect(startBtn, findsOneWidget);
    await tester.tap(startBtn);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.isTestActive, isTrue);
    expect(api.lastStartPath, '/tests/99/attempt');
    expect(api.lastStartBody, isEmpty);

    await controller.resetTest();
    await tester.pumpWidget(const SizedBox.shrink());
    await Get.delete<TestController>(force: true);
  });

  testWidgets('Launching Practice test opens time selector cleanly', (
    tester,
  ) async {
    final storage = MemoryStorage();
    storage.values['user'] = {'user_id': 7};
    final api = MiniTestApi(delay: const Duration(milliseconds: 20));
    final controller = Get.put(
      TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme: toeicTheme(),
        initialRoute: '/test',
        getPages: [GetPage(name: '/test', page: () => const TestScreen())],
      ),
    );
    await tester.pumpAndSettle();

    final practiceBtn = find.text('Chọn thời gian & Làm bài');
    await tester.ensureVisible(practiceBtn);
    await tester.pumpAndSettle();
    await tester.tap(practiceBtn);
    await tester.pumpAndSettle();

    final tf = find.byType(TextField);
    await tester.ensureVisible(tf);
    await tester.pumpAndSettle();
    await tester.enterText(tf, '20');
    await tester.pump();

    final startPractice = find.text('Bắt đầu làm bài (20 phút)');
    await tester.ensureVisible(startPractice);
    await tester.pumpAndSettle();
    await tester.tap(startPractice);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.isTestActive, isTrue);
    expect(api.lastStartPath, '/tests/100/attempt');
    expect(api.lastStartBody?['time_limit'], 20);

    await controller.resetTest();
    await tester.pumpWidget(const SizedBox.shrink());
    await Get.delete<TestController>(force: true);
  });
}
