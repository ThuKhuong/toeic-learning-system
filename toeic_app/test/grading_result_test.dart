import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/result_page.dart';
import 'package:toeic_app/ui/toeic_theme.dart';

void main() {
  testWidgets('Full result labels TOEIC score as an estimate', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: toeicTheme(),
        home: const ResultPage(
          title: 'Full test',
          correct: 150,
          total: 200,
          minutes: 120,
          answers: [],
          grading: {
            'toeic': {'total': 720, 'listening': 420, 'reading': 300},
            'parts': [],
          },
        ),
      ),
    );
    expect(find.text('720/990'), findsOneWidget);
    expect(find.text('TOEIC ước tính'), findsOneWidget);
    expect(find.text('420/495'), findsOneWidget);
    expect(find.text('300/495'), findsOneWidget);
    expect(
      find.textContaining('không phải điểm chính thức ETS'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Part practice shows raw results without a 990 estimate', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: toeicTheme(),
        home: const ResultPage(
          title: 'Part 5',
          correct: 1,
          total: 3,
          minutes: 1,
          answers: [
            {'user_answer': 'A', 'is_correct': true},
            {'user_answer': 'B', 'is_correct': false},
            {'user_answer': null, 'is_correct': false},
          ],
          grading: {
            'toeic': {'total': null, 'listening': null, 'reading': null},
            'parts': [
              {
                'part_number': 5,
                'total': 3,
                'correct': 1,
                'incorrect': 1,
                'unanswered': 1,
                'score': 33,
              },
            ],
          },
        ),
      ),
    );
    expect(find.text('1/3'), findsOneWidget);
    expect(find.textContaining('/990'), findsNothing);
    expect(find.text('Đúng: 1'), findsOneWidget);
    expect(find.text('Sai: 1'), findsOneWidget);
    expect(find.text('Bỏ trống: 1'), findsOneWidget);
    expect(find.text('Part 5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
