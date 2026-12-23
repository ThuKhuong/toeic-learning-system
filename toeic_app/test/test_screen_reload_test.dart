import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:toeic_app/controllers/test_controller.dart';
import 'package:toeic_app/screens/test_screen.dart';
import 'package:toeic_app/ui/toeic_theme.dart';
import 'package:toeic_app/core/api_config.dart';
import 'auth_feedback_test.dart' show MemoryStorage;
import 'resume_attempt_test.dart' show AttemptApi, SilentPlayer;

class ReloadApi extends AttemptApi {
  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/tests') return [];
    return super.get(path, queryParameters: queryParameters);
  }
}

void main() {
  tearDown(() => Get.reset());
  testWidgets(
    'Opening test route after reload restores saved attempt after first frame',
    (tester) async {
      final storage = MemoryStorage();
      storage.values['user'] = {'user_id': 7};
      storage.values[TestController.scopedStorageKey(
            'active_attempt',
            7,
            resolveApiBaseUrl(storedBaseUrl: storage.read('api_base_url')),
          )] =
          42;
      final api = ReloadApi();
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
      expect(tester.takeException(), isNull);
      expect(controller.isTestActive, true);
      expect(controller.currentQuestionIndex, 1);
      expect(controller.selectedAnswers[0], 'B');
      expect(api.starts, 0);
      expect(find.text('Phòng luyện thi'), findsOneWidget);
      expect(controller.resumableAttemptId, 42);
      await controller.resetTest();
      expect(controller.resumableAttemptId, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await Get.delete<TestController>(force: true);
    },
  );

  test('Active attempt is scoped to the signed-in user', () async {
    final storage = MemoryStorage();
    storage.values['user'] = {'user_id': 7};
    final controller = TestController(
      apiClient: ReloadApi(),
      storage: storage,
      audioPlayer: SilentPlayer(),
    );
    addTearDown(controller.onClose);
    await controller.resumeAttempt(42);
    expect(controller.resumableAttemptId, 42);
    storage.values['user'] = {'user_id': 8};
    expect(controller.resumableAttemptId, isNull);
  });
}
