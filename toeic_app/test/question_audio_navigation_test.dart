import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'auth_feedback_test.dart' show MemoryStorage;
import 'resume_attempt_test.dart' show AttemptApi;

class NavigationApi extends AttemptApi {
  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final data = Map<String, dynamic>.from(
      await super.get(path, queryParameters: queryParameters),
    );
    data['current_index'] = 0;
    data['questions'] = [
      for (final entry in [
        (1, 1, '/uploads/1.mp3'),
        (2, 1, '/uploads/2.mp3'),
        (3, 3, '/uploads/32-34.mp3'),
        (4, 3, '/uploads/32-34.mp3'),
        (5, 5, null),
      ])
        {
          'question_id': entry.$1,
          'part_number': entry.$2,
          'material_audio': entry.$3,
          'time_spent': 0,
        },
    ];
    return data;
  }
}

class RecordingPlayer implements AudioPlayer {
  final events = <String>[];
  Completer<Duration?>? blocked;
  ProcessingState state = ProcessingState.ready;
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();
  @override
  ProcessingState get processingState => state;
  @override
  Future<void> seek(Duration? position, {int? index}) async {
    events.add('seek:${position?.inMilliseconds}');
    state = ProcessingState.ready;
  }

  @override
  Future<void> stop() async {
    events.add('stop');
  }

  @override
  Future<void> pause() async {
    events.add('pause');
  }

  @override
  Future<void> play() async {
    events.add('play');
  }

  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<Duration?> setUrl(
    String url, {
    Map<String, String>? headers,
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    events.add('load:$url');
    if (url.endsWith('/1.mp3') && blocked != null) return blocked!.future;
    return const Duration(seconds: 10);
  }

  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> flush() =>
      Future<void>.delayed(const Duration(milliseconds: 10));
  test(
    'Completed audio pauses and rewinds before replaying every time',
    () async {
      final player = RecordingPlayer();
      final controller = TestController(
        apiClient: NavigationApi(),
        storage: MemoryStorage()
          ..values['api_base_url'] = 'http://localhost:3000/api',
        audioPlayer: player,
      );
      addTearDown(controller.onClose);
      await controller.playAudio('/uploads/1.mp3');
      for (var replay = 0; replay < 2; replay++) {
        player.state = ProcessingState.completed;
        player.events.clear();
        await controller.playAudio('/uploads/1.mp3');
        expect(player.events, ['pause', 'seek:0', 'play']);
        expect(controller.isPlayingAudio, true);
      }
      player.events.clear();
      await controller.playAudio('/uploads/1.mp3');
      expect(player.events, ['pause']);
      await controller.playAudio('/uploads/1.mp3');
      expect(player.events, ['pause', 'play']);
    },
  );
  test(
    'Next/back/jump switches recordings, shared audio continues, Reading stops audio',
    () async {
      final player = RecordingPlayer();
      final controller = TestController(
        apiClient: NavigationApi(),
        storage: MemoryStorage()
          ..values['api_base_url'] = 'http://localhost:3000/api',
        audioPlayer: player,
      );
      addTearDown(controller.onClose);
      await controller.resumeAttempt(42);
      await controller.playAudio('/uploads/1.mp3');
      player.events.clear();
      controller.nextQuestion();
      await flush();
      expect(player.events, [
        'stop',
        'load:http://localhost:3000/uploads/2.mp3',
        'play',
      ]);
      expect(controller.currentAudioUrl, '/uploads/2.mp3');
      controller.previousQuestion();
      await flush();
      expect(controller.currentAudioUrl, '/uploads/1.mp3');
      controller.goToQuestion(2);
      await flush();
      expect(controller.currentAudioUrl, '/uploads/32-34.mp3');
      player.events.clear();
      controller.nextQuestion();
      await flush();
      expect(player.events, isEmpty);
      expect(controller.isPlayingAudio, true);
      controller.nextQuestion();
      await flush();
      expect(player.events, ['stop']);
      expect(controller.currentAudioUrl, isNull);
    },
  );
  test(
    'Rapid navigation cannot restart the previous recording after it finishes loading',
    () async {
      final player = RecordingPlayer()..blocked = Completer<Duration?>();
      final controller = TestController(
        apiClient: NavigationApi(),
        storage: MemoryStorage()
          ..values['api_base_url'] = 'http://localhost:3000/api',
        audioPlayer: player,
      );
      addTearDown(controller.onClose);
      await controller.resumeAttempt(42);
      final old = controller.playAudio('/uploads/1.mp3');
      await flush();
      controller.nextQuestion();
      await flush();
      player.blocked!.complete(const Duration(seconds: 10));
      await old;
      await flush();
      expect(controller.currentAudioUrl, '/uploads/2.mp3');
      expect(player.events.where((event) => event == 'play').length, 1);
    },
  );
}
