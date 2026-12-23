// Giao diện flashcard: xem từ, lật thẻ và chọn đã nhớ hoặc cần ôn.
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:get/get.dart';
import '../controllers/vocabulary_study_controller.dart';
import '../ui/toeic_widgets.dart';

class VocabularyStudyScreen extends StatefulWidget {
  final Map<String, dynamic> options;
  final String title;
  const VocabularyStudyScreen({
    super.key,
    required this.options,
    this.title = 'Học flashcard',
  });

  @override
  State<VocabularyStudyScreen> createState() => _VocabularyStudyScreenState();
}

class _VocabularyStudyScreenState extends State<VocabularyStudyScreen> {
  late final c = VocabularyStudyController(options: widget.options);
  final tts = FlutterTts();

  @override
  void initState() {
    super.initState();
    c.start();
  }

  // Đọc từ bằng giọng tiếng Anh của thiết bị.
  Future<void> speak(String word) async {
    try {
      await tts.stop();
      await tts.setLanguage('en-US');
      await tts.setSpeechRate(0.5);
      await tts.speak(word);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa phát được âm thanh. Vui lòng thử lại.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Obx(() {
      if (c.loading.value) {
        return const Center(child: CircularProgressIndicator());
      }
      return SingleChildScrollView(
        child: StudyPage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.error.isNotEmpty) ...[
                Text(
                  c.error.value,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(
                  onPressed: c.saving.value ? null : c.start,
                  child: const Text('Tải lại lượt học'),
                ),
                const SizedBox(height: 12),
              ],
              if (c.words.isEmpty && c.error.isEmpty)
                const StudyEmpty(
                  title: 'Chưa có từ để học',
                  message: 'Hãy thêm từ vào sổ hoặc chọn chủ đề khác.',
                )
              else if (c.completed.value) ...[
                const Icon(Icons.check_circle_outline, size: 64),
                const SizedBox(height: 20),
                Text(
                  'Hoàn thành lượt học!',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  'Đã học ${c.words.length} từ · Đã nhớ ${c.knownCount.value} từ',
                ),
                const Text(
                  'Các từ cần ôn nằm trong mục “Cần ôn” của thư viện.',
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Get.back(),
                  child: const Text('Về thư viện'),
                ),
                OutlinedButton(
                  onPressed: c.start,
                  child: const Text('Học lượt tiếp theo'),
                ),
              ] else if (c.currentWord != null) ...[
                Text('Từ ${c.index.value + 1}/${c.words.length}'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: c.index.value / c.words.length),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Text(
                          '${c.currentWord!['word']}',
                          style: Theme.of(context).textTheme.headlineLarge,
                          textAlign: TextAlign.center,
                        ),
                        if (c.currentWord!['pronunciation'] != null)
                          Text('${c.currentWord!['pronunciation']}'),
                        IconButton(
                          tooltip: 'Nghe phát âm',
                          onPressed: () => speak('${c.currentWord!['word']}'),
                          icon: const Icon(Icons.volume_up_outlined),
                        ),
                        if (c.revealed.value) ...[
                          const Divider(height: 32),
                          if (c.currentWord!['part_of_speech'] != null)
                            Text('${c.currentWord!['part_of_speech']}'),
                          Text(
                            '${c.currentWord!['meaning_vi'] ?? c.currentWord!['meaning_en'] ?? ''}',
                            style: Theme.of(context).textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          if (c.currentWord!['example_sentence'] != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              '${c.currentWord!['example_sentence']}',
                              textAlign: TextAlign.center,
                            ),
                            if (c.currentWord!['example_translation'] != null)
                              Text(
                                '${c.currentWord!['example_translation']}',
                                textAlign: TextAlign.center,
                              ),
                          ],
                        ] else
                          TextButton(
                            onPressed: () => c.revealed.value = true,
                            child: const Text('Lật thẻ xem nghĩa'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (c.saving.value)
                  const Center(child: CircularProgressIndicator())
                else if (c.revealed.value) ...[
                  FilledButton.icon(
                    onPressed: () => c.rate(true),
                    icon: const Icon(Icons.check),
                    label: const Text('Đã nhớ'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => c.rate(false),
                    icon: const Icon(Icons.replay),
                    label: const Text('Cần ôn'),
                  ),
                ],
              ],
            ],
          ),
        ),
      );
    }),
  );
}
