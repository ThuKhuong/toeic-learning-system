import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:toeic_app/controllers/auth_controller.dart';
import 'package:toeic_app/screens/login_screen.dart';
import 'package:toeic_app/screens/register_screen.dart';
import 'package:toeic_app/ui/toeic_theme.dart';
import 'package:toeic_app/ui/toeic_widgets.dart';
import 'auth_feedback_test.dart' show FakeAuthApi, MemoryStorage;

void main() {
  tearDown(() => Get.reset());

  for (final width in [320.0, 390.0, 834.0, 1440.0]) {
    testWidgets('Study navigation and content fit a $width viewport', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        GetMaterialApp(
          theme: toeicTheme(),
          home: StudyScaffold(
            appBar: AppBar(title: const Text('Không gian học tập')),
            bottomNavigationBar: const StudyNavigation(selected: 0),
            body: const SingleChildScrollView(
              child: StudyPage(
                child: StudyAdaptiveGrid(
                  children: [
                    StudyMetric(
                      value: '12',
                      label: 'Bài đã hoàn thành',
                      icon: Icons.task_alt,
                    ),
                    StudyMetric(
                      value: '90',
                      label: 'Phút luyện tập',
                      icon: Icons.schedule,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byType(NavigationBar),
        width < 1000 ? findsOneWidget : findsNothing,
      );
      expect(find.text('Luyện đề'), findsOneWidget);
      final metrics = find.byType(StudyMetric);
      for (var i = 0; i < 2; i++) {
        final bounds = tester.getRect(metrics.at(i));
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(width));
      }
        if (width >= 1440) {
        expect(
          tester.getTopLeft(metrics.at(0)).dy,
          tester.getTopLeft(metrics.at(1)).dy,
        );
        }
    });

    for (final register in [false, true]) {
      testWidgets(
        '${register ? 'Registration' : 'Login'} fits $width and keeps form reachable',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          Get.put(
            AuthController(apiClient: FakeAuthApi(), storage: MemoryStorage()),
            permanent: true,
          );
          await tester.pumpWidget(
            GetMaterialApp(
              theme: toeicTheme(),
              home: register ? const RegisterScreen() : const LoginScreen(),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final fields = find.byType(TextFormField);
          expect(fields, findsNWidgets(register ? 4 : 2));
          for (var i = 0; i < (register ? 4 : 2); i++) {
            final bounds = tester.getRect(fields.at(i));
            expect(bounds.left, greaterThanOrEqualTo(0));
            expect(bounds.right, lessThanOrEqualTo(width));
          }
          await tester.ensureVisible(find.byType(FilledButton));
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.byType(FilledButton)).bottom,
            lessThanOrEqualTo(800),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
