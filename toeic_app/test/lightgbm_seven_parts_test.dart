import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/ai_assessment_page.dart';

void main() {
  for (var part = 1; part <= 7; part++) {
    testWidgets(
      'Seven-Part profile opens practice for Part $part without inference',
      (tester) async {
        var reads = 0;
        int? practiced;
        await tester.pumpWidget(
          MaterialApp(
            home: AiAssessmentPage(
              loadOverview: () async {
                reads++;
                return {
                  'version': 'learning_overview_v1',
                  'totals': {},
                  'parts': [
                    for (var number = 1; number <= 7; number++)
                      {
                        'part': number,
                        'total': 0,
                        'answered': 0,
                        'incorrect': 0,
                        'unanswered': 0,
                        'repeat_answers': 0,
                        'practice_available': true,
                        'ai': {'status': 'not_recorded'},
                      },
                  ],
                };
              },
              onPractice: (selected) => practiced = selected,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.widgetWithText(OutlinedButton, 'Luyện Part $part');
        await tester.scrollUntilVisible(button, 300);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        expect(reads, 1);
        expect(practiced, part);
        expect(find.text('Thử AI'), findsNothing);
        expect(find.text('Xem dự đoán'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
