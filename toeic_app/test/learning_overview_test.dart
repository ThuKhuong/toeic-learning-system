import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/ai_assessment_page.dart';

Map<String, dynamic> overview({bool empty = false}) => {
  'version': 'learning_overview_v1',
  'status': empty ? 'insufficient_data' : 'ready',
  'method': 'descriptive_rules',
  'totals': {
    'attempts': empty ? 0 : 3,
    'answered': empty ? 0 : 40,
    'correct': empty ? 0 : 30,
    'unanswered': 2,
    'correct_rate': empty ? null : .75,
    'first_answered': empty ? 0 : 20,
    'first_correct': empty ? 0 : 10,
    'first_correct_rate': empty ? null : .5,
    'repeat_answers': empty ? 0 : 20,
  },
  'summary': empty
      ? 'Hãy hoàn tất một bài luyện để bắt đầu theo dõi kết quả.'
      : 'Bạn có thể ưu tiên ôn Part 5 dựa trên các câu trả lời lần đầu.',
  'recommendations': [
    {
      'part': 5,
      'title': empty ? 'Làm thêm câu mới ở Part 5' : 'Ôn lại Part 5',
      'action': empty ? 'collect_evidence' : 'review_part',
      'reason': 'Dựa trên bài đã nộp.',
    },
  ],
  'parts': [
    {
      'part': 5,
      'total': 42,
      'answered': empty ? 0 : 40,
      'incorrect': 10,
      'unanswered': 2,
      'repeat_answers': empty ? 0 : 20,
      'first_answers': {
        'answered': empty ? 0 : 20,
        'correct': empty ? 0 : 10,
        'correct_rate': empty ? null : .5,
      },
      'practice_available': true,
      'evidence_status': empty ? 'no_answers' : 'reviewable_sample',
      'trend': {'status': 'insufficient_data'},
    },
  ],
  'skills': {'labeled_first_answers': 0, 'items': []},
  'limitation': 'Kết quả mô tả lịch sử làm bài.',
};

void main() {
  testWidgets(
    'shows real evidence, separates repeated answers and launches suggested practice',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      int? practiced;
      await tester.pumpWidget(
        MaterialApp(
          home: AiAssessmentPage(
            loadOverview: () async => overview(),
            onPractice: (part) => practiced = part,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 bài'), findsOneWidget);
      expect(find.text('30/40 câu'), findsOneWidget);
      expect(find.textContaining('Đã làm đúng 10/20 câu'), findsOneWidget);
      final practice = find.widgetWithText(FilledButton, 'Chọn bài luyện');
      await tester.ensureVisible(practice);
      await tester.tap(practice);
      expect(practiced, 5);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty learner gets new-evidence guidance without fabricated AI percentage',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AiAssessmentPage(
            loadOverview: () async => overview(empty: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Hãy hoàn tất một bài luyện'), findsOneWidget);
      expect(find.textContaining('Làm thêm câu mới ở Part 5'), findsOneWidget);
      expect(find.textContaining('37.1%'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('load errors can be retried without depending on Python', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AiAssessmentPage(
          loadOverview: () async {
            calls++;
            if (calls == 1) throw Exception('offline');
            return overview();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Chưa tải được lịch sử luyện tập'),
      findsOneWidget,
    );
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('30/40 câu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all seven Parts distinguish absent data from an observed Part', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: AiAssessmentPage(loadOverview: () async => overview())),
    );
    await tester.pumpAndSettle();
    for (var part = 1; part <= 7; part++) {
      final card = find.byKey(ValueKey('part-assessment-$part'));
      await tester.scrollUntilVisible(card, 300);
      await tester.ensureVisible(card);
      expect(
        find.descendant(of: card, matching: find.text('Part $part')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Chưa có dữ liệu')),
        part == 5 ? findsNothing : findsOneWidget,
      );
    }
    expect(find.text('Kỹ năng có nhãn'), findsNothing);
    expect(find.text('Xem dự đoán LightGBM — thử nghiệm'), findsNothing);
  });

  testWidgets(
    'trend compares different attempts and experimental AI is status only',
    (tester) async {
      final data = overview();
      final part = (data['parts'] as List).single as Map<String, dynamic>;
      part['trend'] = {
        'status': 'descriptive_comparison',
        'previous_attempt_id': 20,
        'recent_attempt_id': 21,
        'previous_at': '2026-11-19T15:00:00Z',
        'recent_at': '2026-11-20T09:00:00Z',
        'previous_rate': .4,
        'recent_rate': .6,
      };
      part['history_points'] = [
        {
          'attempt_id': 20,
          'end_time': '2026-11-19T15:00:00Z',
          'answered': 30,
          'correct': 12,
          'unanswered': 0,
          'repeat_answers': 0,
        },
        {
          'attempt_id': 21,
          'end_time': '2026-11-20T09:00:00Z',
          'answered': 30,
          'correct': 18,
          'unanswered': 0,
          'repeat_answers': 0,
        },
      ];
      part['ai'] = {
        'status': 'ready',
        'probability': .371,
        'as_of': '2026-11-20T09:00:00Z',
        'ability_label': 'Cần ưu tiên cải thiện',
      };
      await tester.pumpWidget(
        MaterialApp(home: AiAssessmentPage(loadOverview: () async => data)),
      );
      await tester.pumpAndSettle();
      final history = find.byKey(const ValueKey('part-history-5'));
      await tester.scrollUntilVisible(history, 300);
      await tester.ensureVisible(history);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: history, matching: find.text('Lịch sử 2 lượt làm')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Lần trước → lần này:'), findsOneWidget);
      expect(find.textContaining('Cần ưu tiên cải thiện'), findsWidgets);
      expect(find.textContaining('Lượt 20'), findsOneWidget);
      expect(find.textContaining('Lượt 21'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a single-attempt or legacy question-group trend is not called progress',
    (tester) async {
      final data = overview();
      final part = (data['parts'] as List).single as Map<String, dynamic>;
      part['trend'] = {
        'status': 'descriptive_comparison',
        'previous_attempt_id': 20,
        'recent_attempt_id': 20,
        'previous_rate': .4,
        'recent_rate': .6,
        'previous_correct': 4,
        'recent_correct': 6,
      };
      await tester.pumpWidget(
        MaterialApp(home: AiAssessmentPage(loadOverview: () async => data)),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('part-assessment-5'));
      await tester.scrollUntilVisible(card, 300);
      await tester.ensureVisible(card);
      expect(find.textContaining('40.0% → 60.0%'), findsNothing);
      expect(find.textContaining('Xu hướng:'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
