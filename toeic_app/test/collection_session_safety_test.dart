import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/core/api_client.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'package:toeic_app/services/learning_event_queue.dart';
import 'auth_feedback_test.dart' show MemoryStorage;
import 'resume_attempt_test.dart' show AttemptApi, SilentPlayer;

class PendingAdapter implements HttpClientAdapter {
  final started = Completer<RequestOptions>();
  final response = Completer<ResponseBody>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) {
    started.complete(options);
    return response.future;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'late successful response cannot overwrite a different account',
    () async {
      final disk = MemoryStorage();
      disk.values.addAll({
        'user': {'user_id': 1},
        'auth_token': 'old',
        'api_base_url': 'http://localhost:3001/api',
      });
      final adapter = PendingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ApiClient(storage: disk, dio: dio);
      final request = expectLater(
        client.get('/users/me'),
        throwsA(isA<ApiException>()),
      );
      await adapter.started.future;
      disk.values['user'] = {'user_id': 2};
      disk.values['auth_token'] = 'new';
      adapter.response.complete(
        ResponseBody.fromString(
          '{"user_id":1}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await request;
      expect(disk.values['user']['user_id'], 2);
    },
  );
  test('late 401 cannot sign out a newly logged-in learner', () async {
    final disk = MemoryStorage();
    disk.values.addAll({
      'user': {'user_id': 1},
      'auth_token': 'old',
      'api_base_url': 'http://localhost:3001/api',
    });
    final adapter = PendingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3001/api'))
      ..httpClientAdapter = adapter;
    final client = ApiClient(storage: disk, dio: dio);
    final request = expectLater(
      client.get('/users/me'),
      throwsA(isA<ApiException>()),
    );
    final sent = await adapter.started.future;
    expect(sent.headers['Authorization'], 'Bearer old');
    disk.values['user'] = {'user_id': 2};
    disk.values['auth_token'] = 'new';
    adapter.response.complete(
      ResponseBody.fromString(
        '{}',
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    await request;
    expect(disk.values['auth_token'], 'new');
    expect(disk.values['user']['user_id'], 2);
  });

  test(
    'request queued before account switch never uses new credentials',
    () async {
      final disk = MemoryStorage();
      disk.values.addAll({
        'user': {'user_id': 1},
        'auth_token': 'old',
        'api_base_url': 'http://localhost:3001/api',
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3001/api'));
      final entered = Completer<void>(), release = Completer<void>();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            entered.complete();
            await release.future;
            handler.next(options);
          },
        ),
      );
      final adapter = PendingAdapter();
      dio.httpClientAdapter = adapter;
      final client = ApiClient(storage: disk, dio: dio);
      final request = expectLater(
        client.post('/learning-events/batch', {'events': []}),
        throwsA(isA<ApiException>()),
      );
      await entered.future;
      disk.values['user'] = {'user_id': 2};
      disk.values['auth_token'] = 'new';
      release.complete();
      await request;
      expect(adapter.started.isCompleted, false);
      expect(disk.values['auth_token'], 'new');
    },
  );

  for (final change in ['user', 'realm']) {
    test(
      'active controller keeps draft and blocks writes after $change change',
      () async {
        final disk = MemoryStorage();
        disk.values.addAll({
          'user': {'user_id': 7},
          'api_base_url': 'http://localhost:3001/api',
        });
        final api = AttemptApi();
        final events = LearningEventQueue(
          read: disk.read,
          write: disk.write,
          post: (_, body) async => throw StateError('offline'),
          userId: () => disk.values['user']['user_id'] as int,
          realm: () => disk.values['api_base_url'] as String,
          autoRetry: false,
        );
        final controller = TestController(
          apiClient: api,
          storage: disk,
          audioPlayer: SilentPlayer(),
          learningEvents: events,
        );
        await controller.resumeAttempt(42);
        api.offline = true;
        controller.selectAnswer('C');
        await controller.saveProgress();
        await events.drainToDisk();
        final keys = disk.values.keys
            .where((k) => k.startsWith('attempt_progress_v2'))
            .toList();
        final paths = api.paths.length;
        if (change == 'user') {
          disk.values['user'] = {'user_id': 8};
        } else {
          disk.values['api_base_url'] = 'http://another-host:3000/api';
        }
        api.offline = false;
        controller.selectAnswer('A');
        expect(await controller.saveProgress(), false);
        await controller.submitTest();
        expect(controller.resumableAttemptId, isNull);
        expect(api.paths.length, paths);
        expect(keys, isNotEmpty);
        expect(keys.every(disk.values.containsKey), true);
        controller.onClose();
        events.dispose();
      },
    );
  }
}
