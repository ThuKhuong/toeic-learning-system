import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/ai_assessment_page.dart';
import 'learning_overview_test.dart' show overview;

Map<String, dynamic> experiment({bool demo = false, bool offline = false}) => {
  ...overview(),
  'source': {'mode': demo ? 'synthetic_demo' : 'live_readonly'},
  if (demo) 'demo': {'id': 'seven', 'synthetic': true},
  'experiment': {
    'synthetic': demo,
    'as_of': '2026-11-22T10:00:00Z',
    'status': offline
        ? 'model_unavailable_or_partial'
        : 'experimental_unvalidated',
    'order_low_to_high': offline
        ? []
        : [
            {'part': 2, 'probability': .4},
            {'part': 5, 'probability': .7},
          ],
    'demo_recommendations': demo
        ? [
            {
              'title': 'Minh họa ưu tiên Part 2',
              'reason': 'Theo tín hiệu V2 thử nghiệm.',
            },
          ]
        : [],
  },
};

void main() {
  testWidgets('Request failure preserves the loaded statistics', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AiAssessmentPage(
          loadOverview: () async => overview(),
          estimate: (_) async => throw Exception('Connection unavailable'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final btn = find.text('Phân tích năng lực AI (LightGBM V2)');
    await tester.scrollUntilVisible(btn, 300);
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('3 bài'), -300);
    expect(
      find.textContaining('Dữ liệu đã tải được giữ nguyên'),
      findsOneWidget,
    );
    expect(find.text('3 bài'), findsOneWidget);
  });
  testWidgets(
    'Explicit inference shows LightGBM V2 Part ranking and probability percentages',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AiAssessmentPage(
            loadOverview: () async => overview(),
            estimate: (demo) async {
              calls++;
              expect(demo, isNull);
              return experiment();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      final btn = find.text('Phân tích năng lực AI (LightGBM V2)');
      await tester.scrollUntilVisible(btn, 300);
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.scrollUntilVisible(find.text('Điểm mạnh nhất (AI)'), -300);
      expect(find.text('Điểm mạnh nhất (AI)'), findsOneWidget);
      expect(find.text('Cần tập trung ôn (AI)'), findsOneWidget);
      expect(find.textContaining('DỮ LIỆU GIẢ LẬP'), findsNothing);
    },
  );

  testWidgets(
    'Demo is labeled, cannot launch practice, and returns to real history',
    (tester) async {
      var loads = 0, practices = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AiAssessmentPage(
            loadOverview: () async {
              loads++;
              return overview();
            },
            estimate: (id) async {
              expect(id, 'seven');
              return experiment(demo: true);
            },
            onPractice: (_) => practices++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dropdown = find.byType(DropdownButton<String>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demo 03: bảy Part, nhiều lượt').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('DỮ LIỆU GIẢ LẬP'), findsOneWidget);
      final practice = find.widgetWithText(FilledButton, 'Chọn bài luyện');
      await tester.ensureVisible(practice.first);
      expect(tester.widget<FilledButton>(practice.first).onPressed, isNull);
      expect(practices, 0);
      final back = find.text('Về lịch sử thật');
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(loads, 2);
      expect(find.textContaining('DỮ LIỆU GIẢ LẬP'), findsNothing);
    },
  );

  testWidgets('AI outage retains history and displays no fabricated order', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AiAssessmentPage(
          loadOverview: () async => overview(),
          estimate: (_) async => experiment(offline: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final btn = find.text('Phân tích năng lực AI (LightGBM V2)');
    await tester.scrollUntilVisible(btn, 300);
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('3 bài'), -300);
    expect(find.textContaining('Chưa đủ hai Part'), findsOneWidget);
    expect(
      find.textContaining('Một phần hoặc toàn bộ dịch vụ AI'),
      findsOneWidget,
    );
    expect(find.text('3 bài'), findsOneWidget);
  });
}
