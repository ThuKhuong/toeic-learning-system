import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'package:toeic_app/core/api_client.dart';
import 'auth_feedback_test.dart' show MemoryStorage;

class SilentPlayer implements AudioPlayer {
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class AttemptApi implements ApiClient {
  bool offline = false;
  int starts = 0;
  Map<String, dynamic>? saved;
  final paths = <String>[];
  @override
  Future<dynamic> post(String path, Map<String, dynamic> data) async {
    if (path == '/learning-events/batch') {
      return {
        'results': (data['events'] as List)
            .map(
              (event) => {'event_id': event['event_id'], 'status': 'accepted'},
            )
            .toList(),
      };
    }
    starts++;
    throw StateError('Resume must not start a new attempt');
  }

  @override
  Future<dynamic> put(String path, Map<String, dynamic> data) async {
    paths.add(path);
    if (offline) throw const ApiException('Offline');
    saved = data;
    return {'saved': true};
  }

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    paths.add(path);
    return {
      'attempt_id': 42,
      'test': {'test_id': 7, 'test_name': 'Part 2', 'test_type': 'part_test'},
      'current_index': saved?['current_index'] ?? 1,
      'duration_seconds': 600,
      'remaining_seconds': 600 - (saved?['elapsed_seconds'] as int? ?? 120),
      'deadline_at': null,
      'questions': List.generate(
        2,
        (i) => {
          'question_id': i + 1,
          'part_number': 2,
          'question_text': 'Saved question',
          'choices': [
            {'choice_label': 'A', 'choice_text': 'First'},
            {'choice_label': 'B', 'choice_text': 'Second'},
            {'choice_label': 'C', 'choice_text': 'Third'},
          ],
          'user_answer': saved == null
              ? (i == 0 ? 'B' : null)
              : saved!['answers'][i]['user_answer'],
          'time_spent': i == 0 ? 120 : 0,
        },
      ),
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Resume restores exact attempt, selection/index/time and persists changes on exit',
    () async {
      final api = AttemptApi(), storage = MemoryStorage();
      final c = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
      );
      addTearDown(c.onClose);
      await c.resumeAttempt(42);
      expect(c.currentQuestionIndex, 1);
      expect(c.selectedAnswers[0], 'B');
      expect(c.timeRemaining, 480);
      expect(c.isTestActive, true);
      c.selectAnswer('C');
      c.goToQuestion(0);
      await c.resetTest();
      expect(api.saved!['current_index'], 0);
      expect(api.saved!['answers'][1]['user_answer'], 'C');
      expect(c.isTestActive, false);
      await c.resumeAttempt(42);
      expect(c.currentQuestionIndex, 0);
      expect(c.selectedAnswers[1], 'C');
      expect(c.timeRemaining, 480);
      expect(api.starts, 0);
      expect(api.paths.every((p) => p.startsWith('/tests/attempts/42/')), true);
    },
  );
  test(
    'Unsynced answers survive closing and are retried before resume',
    () async {
      final api = AttemptApi(), storage = MemoryStorage();
      final c = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
      );
      await c.resumeAttempt(42);
      api.offline = true;
      c.selectAnswer('A');
      await c.resetTest();
      expect(storage.values['attempt_progress_42'], isNotNull);
      expect(c.syncMessage.value, contains('Chưa đồng bộ'));
      c.onClose();
      api.offline = false;
      final reopened = TestController(
        apiClient: api,
        storage: storage,
        audioPlayer: SilentPlayer(),
      );
      addTearDown(reopened.onClose);
      await reopened.resumeAttempt(42);
      expect(reopened.selectedAnswers[1], 'A');
      expect(storage.values.containsKey('attempt_progress_42'), false);
      expect(api.starts, 0);
    },
  );
}
