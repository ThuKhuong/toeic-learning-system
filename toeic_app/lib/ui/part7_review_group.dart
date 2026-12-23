import 'package:flutter/material.dart';
import 'study_network_image.dart';
import 'toeic_theme.dart';

/// Original passages stay beside the answers; translations are review-only.
class Part7ReviewGroup extends StatelessWidget {
  final String label;
  final List<Map<String, dynamic>> passages;
  final List<Widget> questions;
  final String Function(dynamic) mediaUrl;
  const Part7ReviewGroup({
    super.key,
    required this.label,
    required this.passages,
    required this.questions,
    required this.mediaUrl,
  });

  Widget _reviewText(String title, String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: const Color(0xFFF0F8FC),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        SelectableText(text, style: const TextStyle(height: 1.8)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final original = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Part 7 · Reading',
              style: TextStyle(
                color: ToeicColors.teal,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(label, style: Theme.of(context).textTheme.titleLarge),
            for (final passage in passages) ...[
              const SizedBox(height: 16),
              if ((passage['image_url']?.toString() ?? '').isNotEmpty)
                GestureDetector(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (context) => Dialog.fullscreen(
                      child: Scaffold(
                        appBar: AppBar(title: Text(label)),
                        body: InteractiveViewer(
                          minScale: 0.5,
                          maxScale: 5,
                          child: Center(
                            child: StudyNetworkImage(
                              url: mediaUrl(passage['image_url']),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: StudyNetworkImage(url: mediaUrl(passage['image_url'])),
                ),
              if ((passage['content']?.toString() ?? '').isNotEmpty)
                SelectableText(
                  passage['content'].toString(),
                  style: const TextStyle(height: 1.8),
                ),
            ],
          ],
        ),
      ),
    );
    final answers = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final question in questions)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: question),
        for (final passage in passages) ...[
          if ((passage['translation']?.toString() ?? '').trim().isNotEmpty)
            _reviewText('Bản dịch', passage['translation'].toString()),
          if ((passage['explanation']?.toString() ?? '').trim().isNotEmpty)
            _reviewText(
              'Giải thích đoạn văn',
              passage['explanation'].toString(),
            ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 850
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: original),
                const SizedBox(width: 20),
                Expanded(child: answers),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [original, const SizedBox(height: 12), answers],
            ),
    );
  }
}
