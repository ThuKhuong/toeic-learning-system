import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/services/learning_event_queue.dart';

void main() {
  late Map<String, dynamic> disk;
  late bool offline, failDisk;
  late int uid;
  late String realm;
  late List<Map<String, dynamic>> requests;
  LearningEventQueue queue() {
    return LearningEventQueue(
      read: (k) => disk[k],
      write: (k, v) async {
        if (failDisk) throw StateError('disk full');
        disk[k] = jsonDecode(jsonEncode(v));
      },
      post: (_, body) async {
        requests.add(Map<String, dynamic>.from(jsonDecode(jsonEncode(body))));
        if (offline) throw StateError('offline');
        return {
          'results': (body['events'] as List)
              .map((e) => {'event_id': e['event_id'], 'status': 'accepted'})
              .toList(),
        };
      },
      userId: () => uid,
      realm: () => realm,
      autoRetry: false,
    );
  }

  setUp(() {
    disk = {};
    offline = false;
    failDisk = false;
    uid = 1;
    realm = 'http://dev/api';
    requests = [];
  });
  test(
    'offline changes survive restart with the same IDs and sequence',
    () async {
      var q = queue();
      await q.enqueue(
        'ANSWER_SUBMITTED',
        attemptId: 1,
        questionId: 2,
        payload: {'new_answer': 'A'},
      );
      await q.enqueue(
        'ANSWER_CHANGED',
        attemptId: 1,
        questionId: 2,
        payload: {'previous_answer': 'A', 'new_answer': 'B'},
      );
      final original = q.exportCurrentUserQueue()!['events'];
      offline = true;
      await q.flush();
      q.dispose();
      q = queue();
      expect(q.exportCurrentUserQueue()!['events'], original);
      offline = false;
      await q.flush();
      expect(requests.last['events'], original);
      expect(q.exportCurrentUserQueue()!['events'], isEmpty);
      q.dispose();
    },
  );
  test('lost response retries exactly the same event identity', () async {
    final q = queue();
    await q.enqueue('QUESTION_VIEWED', attemptId: 1, questionId: 2);
    offline = true;
    await q.flush();
    offline = false;
    await q.flush();
    expect(requests[0]['events'], requests[1]['events']);
    q.dispose();
  });
  test('account and API environment queues never mix', () async {
    final q = queue();
    await q.enqueue('QUESTION_VIEWED', attemptId: 1, questionId: 2);
    uid = 2;
    await q.flush();
    expect(requests, isEmpty);
    uid = 1;
    realm = 'http://production/api';
    await q.flush();
    expect(requests, isEmpty);
    realm = 'http://dev/api';
    await q.flush();
    expect(requests.single['events'][0]['user_id'], 1);
    q.dispose();
  });
  test(
    'every answer transition retained; unchanged autosaves do not create events',
    () async {
      final q = queue();
      for (final answer in ['A', 'B', 'A', 'C']) {
        await q.enqueue(
          'ANSWER_CHANGED',
          attemptId: 1,
          questionId: 2,
          payload: {'new_answer': answer},
        );
      }
      final events = q.exportCurrentUserQueue()!['events'] as List;
      expect(events.map((e) => e['event_payload']['new_answer']).toList(), [
        'A',
        'B',
        'A',
        'C',
      ]);
      expect(events.map((e) => e['client_sequence']).toList(), [1, 2, 3, 4]);
      q.dispose();
    },
  );
  test(
    'disk write failure retains volatile events and retries durable storage',
    () async {
      final q = queue();
      failDisk = true;
      await q.enqueue('QUESTION_VIEWED', attemptId: 1, questionId: 2);
      expect(q.exportCurrentUserQueue()!['events'], hasLength(1));
      expect(disk, isEmpty);
      failDisk = false;
      await q.flush();
      expect(disk, isNotEmpty);
      expect(requests, hasLength(1));
      q.dispose();
    },
  );
  test(
    'permanent rejection is quarantined with payload, not silently deleted',
    () async {
      final q = LearningEventQueue(
        read: (k) => disk[k],
        write: (k, v) async {
          disk[k] = jsonDecode(jsonEncode(v));
        },
        post: (_, body) async => {
          'results': (body['events'] as List)
              .map(
                (e) => {
                  'event_id': e['event_id'],
                  'status': 'rejected',
                  'code': 403,
                },
              )
              .toList(),
        },
        userId: () => uid,
        realm: () => realm,
        autoRetry: false,
      );
      await q.enqueue('QUESTION_VIEWED', attemptId: 1, questionId: 2);
      await q.flush();
      expect(q.exportCurrentUserQueue()!['events'], isEmpty);
      expect(
        q.exportCurrentUserQueue()!['rejected'][0]['event']['question_id'],
        2,
      );
      q.dispose();
    },
  );
  test('payload is captured before later mutable UI changes', () async {
    final q = queue(), payload = {'new_answer': 'A'};
    final saving = q.enqueue(
      'ANSWER_SUBMITTED',
      attemptId: 1,
      questionId: 2,
      payload: payload,
    );
    payload['new_answer'] = 'D';
    await saving;
    expect(
      q.exportCurrentUserQueue()!['events'][0]['event_payload']['new_answer'],
      'A',
    );
    q.dispose();
  });
  test(
    'more than one batch drains without overwriting concurrently persisted events',
    () async {
      final q = queue();
      for (var i = 0; i < 55; i++) {
        await q.enqueue('QUESTION_VIEWED', attemptId: 1, questionId: 2);
      }
      await q.flush();
      expect(q.exportCurrentUserQueue()!['events'], hasLength(5));
      await q.enqueue('QUESTION_VIEWED', attemptId: 1, questionId: 2);
      await q.flush();
      expect(requests.map((r) => (r['events'] as List).length).toList(), [
        50,
        6,
      ]);
      q.dispose();
    },
  );
}
