import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'package:toeic_app/screens/test_screen.dart';
import 'auth_feedback_test.dart' show MemoryStorage;
import 'resume_attempt_test.dart' show AttemptApi, SilentPlayer;

class GroupApi extends AttemptApi {
  GroupApi({this.part = 4, this.sharedAudio = false});
  final int part;
  final bool sharedAudio;
  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/tests') return [];
    final data = Map<String, dynamic>.from(
      await super.get(path, queryParameters: queryParameters),
    );
    data['current_index'] = 1; // Resume in the middle of the first group.
    data['questions'] = [
      for (var i = 0; i < 6; i++)
        {
          'question_id': 100 + i,
          'part_number': part,
          'group_id': i ~/ 3,
          'material_audio': '/uploads/group${sharedAudio ? 0 : i ~/ 3}.mp3',
          'question_text': 'Listening question ${i + 1}',
          'choices': [
            for (final label in ['A', 'B', 'C', 'D'])
              {
                'choice_label': label,
                'choice_text': 'Option $label for ${i + 1}',
              },
          ],
        },
    ];
    return data;
  }
}

class PassageApi extends GroupApi {
  PassageApi({int part = 6, this.groupSize = 4}) : super(part: part);
  final int groupSize;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final data = await super.get(path, queryParameters: queryParameters);
    if (data is Map && data['questions'] is List) {
      data['questions'] = [
        for (var i = 0; i < groupSize * 2; i++)
          {
            'question_id': 200 + i,
            'part_number': part,
            'passage_id': i ~/ groupSize,
            'passage_content': 'Shared passage ${i ~/ groupSize}',
            'question_text': 'Reading question ${i + 1}',
            'choices': <dynamic>[],
          },
      ];
    }
    return data;
  }
}

void main() {
  for (final size in [2, 3, 4]) {
    testWidgets('Part 7 groups $size questions under one passage', (
      tester,
    ) async {
      final c = Get.put(
        TestController(
          apiClient: PassageApi(part: 7, groupSize: size),
          storage: MemoryStorage(),
          audioPlayer: SilentPlayer(),
        ),
      );
      await c.resumeAttempt(42);
      await tester.pumpWidget(const GetMaterialApp(home: TestScreen()));
      await tester.pumpAndSettle();
      expect(c.visibleQuestionIndices, List.generate(size, (i) => i));
      expect(find.text('Shared passage 0'), findsOneWidget);
      for (var i = 1; i <= size; i++) {
        expect(find.text('Reading question $i'), findsOneWidget);
      }
      c.selectAnswerAt(size - 1, 'B');
      c.nextQuestion();
      await tester.pumpAndSettle();
      expect(c.visibleQuestionIndices, List.generate(size, (i) => size + i));
      expect(find.text('Shared passage 1'), findsOneWidget);
      c.previousQuestion();
      expect(c.visibleQuestionIndices, List.generate(size, (i) => i));
      expect(c.selectedAnswers[size - 1], 'B');
      await tester.pumpWidget(const SizedBox.shrink());
      await Get.delete<TestController>(force: true);
      Get.reset();
    });
  }
  testWidgets(
    'Part 6 shows one passage for four questions and navigates passages',
    (tester) async {
      final c = Get.put(
        TestController(
          apiClient: PassageApi(),
          storage: MemoryStorage(),
          audioPlayer: SilentPlayer(),
        ),
      );
      await c.resumeAttempt(42);
      await tester.pumpWidget(const GetMaterialApp(home: TestScreen()));
      await tester.pumpAndSettle();
      expect(c.visibleQuestionIndices, [0, 1, 2, 3]);
      expect(find.text('Shared passage 0'), findsOneWidget);
      for (var i = 1; i <= 4; i++) {
        expect(find.text('Reading question $i'), findsOneWidget);
      }
      c.selectAnswerAt(3, 'C');
      expect(c.selectedAnswers[3], 'C');
      c.nextQuestion();
      await tester.pumpAndSettle();
      expect(c.visibleQuestionIndices, [4, 5, 6, 7]);
      expect(find.text('Shared passage 1'), findsOneWidget);
      c.previousQuestion();
      expect(c.visibleQuestionIndices, [0, 1, 2, 3]);
      expect(c.selectedAnswers[3], 'C');
      await tester.pumpWidget(const SizedBox.shrink());
      await Get.delete<TestController>(force: true);
      Get.reset();
    },
  );
  for (final part in [3, 4]) {
    testWidgets(
      'Part $part shares one audio page, preserves separate answers and navigates groups',
      (tester) async {
        final c = Get.put(
          TestController(
            apiClient: GroupApi(part: part),
            storage: MemoryStorage(),
            audioPlayer: SilentPlayer(),
          ),
        );
        await c.resumeAttempt(42);
        c.selectAnswerAt(0, 'B');
        await tester.pumpWidget(const GetMaterialApp(home: TestScreen()));
        await tester.pumpAndSettle();
        expect(c.visibleQuestionIndices, [0, 1, 2]);
        for (var i = 1; i <= 3; i++) {
          expect(find.text('Listening question $i'), findsOneWidget);
        }
        expect(find.text('Listening question 4'), findsNothing);
        expect(find.text('Bài nghe'), findsOneWidget);
        final answer = find.text('Option C for 3');
        await tester.ensureVisible(answer);
        await tester.tap(answer);
        await tester.pumpAndSettle();
        expect(c.selectedAnswers[2], 'C');
        expect(c.selectedAnswers[0], 'B');
        c.nextQuestion();
        await tester.pumpAndSettle();
        expect(c.visibleQuestionIndices, [3, 4, 5]);
        expect(find.text('Listening question 4'), findsOneWidget);
        c.previousQuestion();
        await tester.pumpAndSettle();
        expect(c.visibleQuestionIndices, [0, 1, 2]);
        expect(c.selectedAnswers[2], 'C');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await Get.delete<TestController>(force: true);
        Get.reset();
      },
    );
  }
  testWidgets('Part 3 does not merge different groups sharing an audio file', (
    tester,
  ) async {
    final c = Get.put(
      TestController(
        apiClient: GroupApi(part: 3, sharedAudio: true),
        storage: MemoryStorage(),
        audioPlayer: SilentPlayer(),
      ),
    );
    await c.resumeAttempt(42);
    expect(c.visibleQuestionIndices, [0, 1, 2]);
    c.nextQuestion();
    expect(c.visibleQuestionIndices, [3, 4, 5]);
    await Get.delete<TestController>(force: true);
    Get.reset();
  });
  testWidgets('Part 2 still displays one question per page', (tester) async {
    final c = Get.put(
      TestController(
        apiClient: GroupApi(part: 2, sharedAudio: true),
        storage: MemoryStorage(),
        audioPlayer: SilentPlayer(),
      ),
    );
    await c.resumeAttempt(42);
    expect(c.visibleQuestionIndices, [1]);
    c.nextQuestion();
    expect(c.visibleQuestionIndices, [2]);
    await Get.delete<TestController>(force: true);
    Get.reset();
  });
}
