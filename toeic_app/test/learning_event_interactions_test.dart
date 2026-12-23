import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'package:toeic_app/controllers/vocabulary_study_controller.dart';
import 'package:toeic_app/core/api_client.dart';
import 'package:toeic_app/services/learning_event_queue.dart';
import 'package:toeic_app/ui/learning_exposure.dart';
import 'auth_feedback_test.dart' show MemoryStorage;
import 'resume_attempt_test.dart' show AttemptApi, SilentPlayer;

LearningEventQueue outbox(MemoryStorage storage) => LearningEventQueue(
  read: storage.read,
  write: storage.write,
  post: (_, __) async => throw StateError('offline fixture'),
  userId: () => 7,
  realm: () => 'fixture://isolated',
  autoRetry: false,
);

class LessonApi implements ApiClient {
  Map<String, dynamic> response(bool completed) => {
    'session_id': 4,
    'words': [
      {'vocab_id': 1, 'word': 'fixture'},
    ],
    'current_index': completed ? 1 : 0,
    'known_count': completed ? 1 : 0,
    'completed': completed,
  };
  @override
  Future<dynamic> post(String p, Map<String, dynamic> b) async =>
      response(false);
  @override
  Future<dynamic> put(String p, Map<String, dynamic> b) async => response(true);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'active attempt and drafts are isolated by user and API environment',
    () async {
      final storage = MemoryStorage();
      storage.values['user'] = {'user_id': 7};
      storage.values['api_base_url'] = 'http://dev-one/api';
      final api = AttemptApi(), events = outbox(storage);
      final first = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
        learningEvents: events,
      );
      await first.resumeAttempt(42);
      api.offline = true;
      first.selectAnswer('C');
      await first.saveProgress();
      first.onClose();
      final retained = storage.values.keys
          .where((k) => k.startsWith('attempt_progress_v2_'))
          .toList();
      expect(retained, hasLength(1));
      storage.values['api_base_url'] = 'http://dev-two/api';
      api.offline = false;
      api.saved = null;
      final second = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
        learningEvents: events,
      );
      expect(second.resumableAttemptId, isNull);
      await second.resumeAttempt(42);
      expect(api.saved, isNull);
      expect(storage.values.containsKey(retained.single), true);
      second.onClose();
      events.dispose();
    },
  );
  test(
    'actual controller keeps A-B-C offline interactions and resumes final C',
    () async {
      final storage = MemoryStorage(),
          api = AttemptApi(),
          events = outbox(storage);
      var controller = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
        learningEvents: events,
      );
      await controller.resumeAttempt(42);
      api.offline = true;
      controller.selectAnswer('A');
      controller.selectAnswer('B');
      controller.selectAnswer('C');
      controller.selectAnswer('C');
      await controller.saveProgress();
      await events.drainToDisk();
      final answers = (events.exportCurrentUserQueue()!['events'] as List)
          .where((e) => e['event_type'].startsWith('ANSWER_'))
          .toList();
      expect(answers.map((e) => e['event_payload']['new_answer']).toList(), [
        'A',
        'B',
        'C',
      ]);
      expect(answers.map((e) => e['event_type']).toList(), [
        'ANSWER_SUBMITTED',
        'ANSWER_CHANGED',
        'ANSWER_CHANGED',
      ]);
      final ids = answers.map((e) => e['event_id']).toList();
      await controller.pauseAttempt();
      controller.onClose();
      events.dispose();
      api.offline = false;
      final restarted = outbox(storage);
      controller = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
        learningEvents: restarted,
      );
      await controller.resumeAttempt(42);
      expect(controller.selectedAnswers[1], 'C');
      expect(api.starts, 0);
      final retained = (restarted.exportCurrentUserQueue()!['events'] as List)
          .where((e) => e['event_type'].startsWith('ANSWER_'))
          .toList();
      expect(retained.map((e) => e['event_id']).toList(), ids);
      controller.onClose();
      restarted.dispose();
    },
  );
  testWidgets('explanation is tracked only once after entering viewport', (
    tester,
  ) async {
    final storage = MemoryStorage(), events = outbox(storage);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 1200),
                LearningExplanationExposure(
                  events: events,
                  answer: const {'attempt_id': 1, 'question_id': 2},
                  child: const SizedBox(
                    height: 100,
                    child: Text('Fixture explanation'),
                  ),
                ),
                const SizedBox(height: 300),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(events.exportCurrentUserQueue()!['events'], isEmpty);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -1100),
    );
    await tester.pumpAndSettle();
    await events.drainToDisk();
    final recorded = events.exportCurrentUserQueue()!['events'] as List;
    expect(recorded, hasLength(1));
    expect(recorded.single['event_type'], 'EXPLANATION_VIEWED');
    await tester.pump();
    expect(events.exportCurrentUserQueue()!['events'], hasLength(1));
    await tester.pumpWidget(const SizedBox());
    events.dispose();
  });
  test(
    'vocabulary study emits typed lesson lifecycle, separate from TOEIC KC',
    () async {
      final storage = MemoryStorage(), events = outbox(storage);
      final controller = VocabularyStudyController(
        apiClient: LessonApi(),
        options: const {},
        learningEvents: events,
      );
      await controller.start();
      controller.revealed.value = true;
      await controller.rate(true);
      await events.drainToDisk();
      final recorded = events.exportCurrentUserQueue()!['events'] as List;
      expect(recorded.map((e) => e['event_type']).toList(), [
        'LESSON_STARTED',
        'LESSON_COMPLETED',
      ]);
      expect(
        recorded.every(
          (e) =>
              e['lesson_id'] == 'vocabulary_study_session:4' &&
              e['attempt_id'] == null,
        ),
        true,
      );
      events.dispose();
    },
  );
}
