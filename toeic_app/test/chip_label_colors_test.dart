import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/ui/toeic_theme.dart';

void main() {
  testWidgets('Practice and vocabulary filters remain readable when selected', (
    tester,
  ) async {
    var selected = 'Tất cả';
    await tester.pumpWidget(
      MaterialApp(
        theme: toeicTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Wrap(
              children: [
                for (final label in ['Tất cả', 'Part 1', 'Đánh dấu', 'Cần ôn'])
                  ChoiceChip(
                    label: Text(label),
                    selected: selected == label,
                    onSelected: (_) => setState(() => selected = label),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    Color? labelColor(String label) => tester
        .widget<RichText>(
          find.descendant(of: find.text(label), matching: find.byType(RichText)),
        )
        .text
        .style
        ?.color;
    expect(labelColor('Tất cả'), ToeicColors.teal);
    expect(labelColor('Part 1'), ToeicColors.ink);
    for (final label in ['Part 1', 'Đánh dấu', 'Cần ôn']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(labelColor(label), ToeicColors.teal);
      expect(labelColor('Tất cả'), ToeicColors.ink);
    }
  });

  test('Chip text has sufficient contrast on white and mint backgrounds', () {
    double contrast(Color foreground, Color background) {
      final a = foreground.computeLuminance(), b = background.computeLuminance();
      return ((a > b ? a : b) + .05) / ((a > b ? b : a) + .05);
    }

    expect(contrast(ToeicColors.ink, Colors.white), greaterThanOrEqualTo(4.5));
    expect(
      contrast(ToeicColors.teal, ToeicColors.mint),
      greaterThanOrEqualTo(4.5),
    );
  });
}
