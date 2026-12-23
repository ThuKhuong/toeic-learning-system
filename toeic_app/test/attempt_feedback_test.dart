import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/result_page.dart';
import 'package:toeic_app/ui/toeic_theme.dart';

void main() {
  testWidgets('Saved feedback shows evidence and practice action on mobile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: toeicTheme(),
        home: ResultPage(
          title: 'Bài luyện',
          correct: 1,
          total: 3,
          minutes: 1,
          answers: const [],
          onPracticePart: (part) => selected = part,
          grading: const {
            'feedback': {
              'status': 'ready',
              'summary': 'Xem lại Part 3 của bài này.',
              'parts': [
                {
                  'part': 3,
                  'total': 3,
                  'correct': 1,
                  'message': 'Part 3: đúng 1/3 câu, sai 1 câu, bỏ trống 1 câu.',
                },
              ],
              'recommendations': [
                {'part': 3, 'label': 'Luyện thêm Part 3'},
              ],
              'limitation': 'Chỉ mô tả bài vừa nộp.',
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nhận xét & hướng luyện tập'), findsOneWidget);
    expect(
      find.text('Part 3: đúng 1/3 câu, sai 1 câu, bỏ trống 1 câu.'),
      findsOneWidget,
    );
    final action = find.widgetWithText(OutlinedButton, 'Luyện thêm Part 3');
    await tester.ensureVisible(action);
    await tester.tap(action);
    expect(selected, 3);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Insufficient evidence has no practice recommendation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: toeicTheme(),
        home: const ResultPage(
          title: 'Bài luyện',
          correct: 0,
          total: 3,
          minutes: 1,
          answers: [],
          grading: {
            'feedback': {
              'status': 'insufficient_data',
              'summary': 'Chưa có câu trả lời.',
              'parts': [],
              'recommendations': [],
            },
          },
        ),
      ),
    );
    expect(find.text('Chưa có câu trả lời.'), findsOneWidget);
    expect(find.textContaining('Luyện thêm Part'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
