

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:toeic_app/controllers/auth_controller.dart';
import 'package:toeic_app/controllers/home_controller.dart';

import 'package:toeic_app/screens/home_screen.dart';
import 'package:toeic_app/screens/login_screen.dart';
import 'package:toeic_app/ui/toeic_theme.dart';
import 'package:toeic_app/ui/result_page.dart';
import 'auth_feedback_test.dart' show MemoryStorage, FakeAuthApi;

class DashboardApi extends FakeAuthApi {
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? queryParameters}) async => [
    {'attempt_id': 1, 'test_name': 'Part 5 · Incomplete Sentences', 'is_completed': true, 'time_spent': 12, 'total_correct': 24, 'total_questions': 30, 'start_time': '2026-09-23T08:00:00Z'},
  ];
}
void main() {
  tearDown(() => Get.reset());
  for (final size in [const Size(360, 800), const Size(820, 1000)]) {
    testWidgets('Dashboard layout and part navigation at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final storage = MemoryStorage()..values.addAll({'auth_token': 'test', 'user': {'user_id': 1, 'full_name': 'Minh Anh'}});
      Get.put(AuthController(apiClient: FakeAuthApi(), storage: storage));
      Get.put(HomeController(apiClient: DashboardApi()));
      final key = GlobalKey();
      await tester.pumpWidget(GetMaterialApp(theme: toeicTheme(), home: RepaintBoundary(key: key, child: const HomeScreen()), getPages: [GetPage(name: '/test', page: () => const Scaffold(body: Text('Practice destination')))]));
      await tester.pumpAndSettle();
      expect(find.text('Xin chào, Minh Anh'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Part 5'));
      await tester.tap(find.text('Part 5'));
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/test');
      expect(Get.arguments, {'part': 5});
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Login remains scrollable with large text on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Get.put(AuthController(apiClient: FakeAuthApi(), storage: MemoryStorage()));
    await tester.pumpWidget(GetMaterialApp(theme: toeicTheme(), builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!), home: const LoginScreen()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(FilledButton));
    expect(tester.takeException(), isNull);
  });
  testWidgets('Review filters distinguish wrong and unanswered questions', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: toeicTheme(), home: const ResultPage(title: 'Part 5', correct: 1, total: 3, minutes: 2, answers: [
      {'question_text': 'Correct question', 'user_answer': 'A', 'correct_answer': 'A', 'is_correct': true},
      {'question_text': 'Wrong question', 'user_answer': 'A', 'correct_answer': 'B', 'is_correct': false},
      {'question_text': 'Blank question', 'user_answer': null, 'correct_answer': 'C', 'is_correct': false},
    ])));
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Cần xem lại'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cần xem lại'));
    await tester.pumpAndSettle();
    expect(find.text('Correct question'), findsNothing);
    expect(find.text('Wrong question'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bỏ trống'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong question'), findsNothing);
    expect(find.text('Blank question'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}



