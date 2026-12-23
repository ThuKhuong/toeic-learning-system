// Hiển thị nhận xét và nút luyện tiếp từ dữ liệu feedback của backend.
import 'package:flutter/material.dart';
import 'toeic_theme.dart';
import 'toeic_widgets.dart';

class AttemptFeedbackCard extends StatelessWidget {
  final Map<String, dynamic> feedback;
  final ValueChanged<int>? onPractice;
  const AttemptFeedbackCard({
    super.key,
    required this.feedback,
    this.onPractice,
  });

  @override
  Widget build(BuildContext context) {
    final parts = feedback['parts'] as List? ?? [];
    final recommendations = feedback['recommendations'] as List? ?? [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhận xét & hướng luyện tập',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              feedback['summary']?.toString() ?? '',
              style: const TextStyle(height: 1.5, fontSize: 13),
            ),
            for (final part in parts)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      part['message']?.toString() ?? '',
                      style: const TextStyle(height: 1.5, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: studyInt(part['total']) > 0
                          ? studyInt(part['correct']) / studyInt(part['total'])
                          : 0,
                      color: ToeicColors.teal,
                      backgroundColor: ToeicColors.mint,
                      minHeight: 4,
                    ),
                  ],
                ),
              ),
            if (recommendations.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final recommendation in recommendations)
                    if (studyInt(recommendation['part']) >= 1 &&
                        studyInt(recommendation['part']) <= 7)
                      OutlinedButton.icon(
                        onPressed: onPractice == null
                            ? null
                            : () =>
                                  onPractice!(studyInt(recommendation['part'])),
                        icon: const Icon(Icons.play_arrow_rounded, size: 16),
                        label: Text(
                          recommendation['label']?.toString() ?? 'Luyện tiếp',
                        ),
                      ),
                ],
              ),
            ],
            if ((feedback['limitation']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                feedback['limitation'].toString(),
                style: const TextStyle(
                  color: ToeicColors.muted,
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
