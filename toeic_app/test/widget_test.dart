import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/screens/attempt_results_screen.dart';

void main() {
  testWidgets(
    'Saved result renders snapshot and unanswered question without auth or API',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AttemptResultsScreen(
            result: {
              // Legacy fields stay harmless and never render model UI.
              'ai_prediction': {'status': 'ready', 'probability': .371},
              'question_prediction': {'status': 'ready', 'questions': []},
              'attempt': {
                'test_name': 'Đề thử',
                'total_correct': 0,
                'total_questions': 1,
              },
              'answers': [
                {
                  'question_id': 1,
                  'question_text': 'Nội dung đã lưu',
                  'correct_answer': 'B',
                  'user_answer': null,
                  'is_correct': false,
                  'explanation': 'Giải thích đã lưu',
                },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kết quả: Đề thử'), findsOneWidget);
      expect(find.text('0/1'), findsOneWidget);
      expect(find.text('Nội dung đã lưu'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('Giải thích đã lưu'), findsOneWidget);
      expect(find.text('Đánh giá theo 7 Part'), findsOneWidget);
      expect(find.textContaining('37.1%'), findsNothing);
      expect(find.text('Thử lại dự đoán AI'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
