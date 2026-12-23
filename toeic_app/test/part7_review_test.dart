import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/result_page.dart';
import 'package:toeic_app/ui/toeic_theme.dart';

void main() {
  for (final width in [390.0, 1400.0]) {
    testWidgets('Part 7 groups passages, translations and answers at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final answers = [149, 150]
          .map(
            (number) => <String, dynamic>{
              'question_id': number,
              'group_id': 8,
              'part_number': 7,
              'source_question_number': number,
              'question_text': 'Question $number',
              'correct_answer': 'A',
              'user_answer': number == 149 ? 'A' : 'B',
              'is_correct': number == 149,
              'explanation': 'Lời giải $number',
              'choices': ['A', 'B', 'C', 'D']
                  .map(
                    (label) => {
                      'choice_label': label,
                      'choice_text': 'Option $number $label',
                    },
                  )
                  .toList(),
              'passages': [
                {
                  'passage_id': 2,
                  'content': 'Original flyer',
                  'translation': 'Bản dịch tờ rơi',
                  'explanation': 'Dẫn chứng từ đoạn văn',
                },
              ],
            },
          )
          .toList();
      await tester.pumpWidget(
        MaterialApp(
          theme: toeicTheme(),
          home: ResultPage(
            title: 'Part 7',
            correct: 1,
            total: 2,
            minutes: 1,
            answers: answers,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Câu 149–150'), findsOneWidget);
      expect(find.text('Original flyer'), findsOneWidget);
      expect(find.text('Bản dịch tờ rơi'), findsOneWidget);
      expect(find.text('Dẫn chứng từ đoạn văn'), findsOneWidget);
      expect(find.text('CÂU 149'), findsOneWidget);
      expect(find.text('CÂU 150'), findsOneWidget);
      expect(find.text('Bạn chọn · Đáp án đúng'), findsOneWidget);
      expect(find.text('Lời giải 149'), findsOneWidget);
      expect(find.text('Lời giải 150'), findsOneWidget);
      final original = tester.getTopLeft(find.text('Original flyer'));
      final question = tester.getTopLeft(find.text('Question 149'));
      if (width >= 850) {
        expect(question.dx, greaterThan(original.dx));
      } else {
        expect(question.dy, greaterThan(original.dy));
      }
      expect(tester.takeException(), isNull);
      final wrongFilter = find.widgetWithText(ChoiceChip, 'Cần xem lại');
      await tester.ensureVisible(wrongFilter);
      await tester.tap(wrongFilter);
      await tester.pumpAndSettle();
      expect(find.text('Question 149'), findsNothing);
      expect(find.text('Question 150'), findsOneWidget);
      expect(find.text('Câu 149–150'), findsOneWidget);
      expect(find.text('Bản dịch tờ rơi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
