// Giao diện chọn chủ đề, trả lời quiz và chuyển sang kết quả sau khi nộp.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/vocab_quiz_controller.dart';
import '../ui/toeic_widgets.dart';
import '../ui/toeic_theme.dart';
import 'vocab_quiz_results_screen.dart';

class VocabQuizScreen extends StatelessWidget {
  const VocabQuizScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Get.find<VocabQuizController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Ôn tập từ vựng')),
      body: Obx(() {
        if (c.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
          child: StudyPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c.error.isNotEmpty) ...[
                  Text(
                    c.error.value,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  if (c.currentQuestion == null)
                    TextButton(
                      onPressed: () =>
                          c.hasSelectedTopic ? c.loadQuiz() : c.loadTopics(),
                      child: const Text('Thử lại'),
                    ),
                  const SizedBox(height: 16),
                ],
                if (!c.hasSelectedTopic) ...[
                  Card(
                    color: ToeicColors.mint,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: const Icon(
                        Icons.shuffle,
                        color: ToeicColors.teal,
                        size: 20,
                      ),
                      title: const Text(
                        'Ôn tập tổng hợp',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      trailing: const Icon(Icons.arrow_forward, size: 18),
                      onTap: () => c.startQuizWithTopic(null),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...c.topics.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          leading: const Icon(Icons.folder_open),
                          title: Text('${t['topic_name']}'),
                          subtitle: Text('${t['word_count'] ?? 0} từ vựng'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () =>
                              c.startQuizWithTopic(studyInt(t['topic_id'])),
                        ),
                      ),
                    ),
                  ),
                  if (c.topics.isEmpty)
                    StudyEmpty(
                      title: 'Chưa có chủ đề',
                      message: 'Tải lại thư viện để kiểm tra.',
                      onRetry: c.loadTopics,
                    ),
                ] else if (c.currentQuestion == null)
                  StudyEmpty(
                    title: 'Chưa có câu hỏi',
                    message: 'Chọn chủ đề khác để bắt đầu ôn tập.',
                    onRetry: c.resetToTopicSelection,
                  )
                else ...[
                  Row(
                    children: [
                      StudyTag(
                        'Câu ${c.currentIndex + 1}/${c.questions.length}',
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: c.submitting.value
                            ? null
                            : c.resetToTopicSelection,
                        child: const Text('Đổi chủ đề'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: (c.currentIndex + 1) / c.questions.length,
                  ),
                  const SizedBox(height: 28),
                  Text(
                    '${c.currentQuestion!['prompt'] ?? 'Chọn nghĩa phù hợp với từ'}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${c.currentQuestion!['word'] ?? ''}',
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 28),
                  ...(c.currentQuestion!['choices'] as List).map((raw) {
                    final choice = Map<String, dynamic>.from(raw);
                    final label = '${choice['label']}';
                    final selected = c.selectedLabelForCurrent == label;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        color: selected ? ToeicColors.mint : Colors.white,
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(12),
                          leading: CircleAvatar(
                            backgroundColor: selected
                                ? ToeicColors.teal
                                : ToeicColors.background,
                            foregroundColor: selected
                                ? Colors.white
                                : ToeicColors.ink,
                            child: Text(label),
                          ),
                          title: Text('${choice['text']}'),
                          trailing: selected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: ToeicColors.teal,
                                )
                              : null,
                          onTap: c.submitting.value
                              ? null
                              : () => c.selectAnswer(label),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed:
                              c.currentIndex > 0 && !c.submitting.value
                              ? c.prev
                              : null,
                          child: const Text('Câu trước'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: c.submitting.value
                              ? null
                              : () async {
                                  if (c.currentIndex < c.questions.length - 1) {
                                    c.next();
                                  } else {
                                    final result = await c.finishAndSubmit();
                                    if (result != null) {
                                      Get.to(
                                        () => VocabQuizResultsScreen(
                                          controller: c,
                                        ),
                                      );
                                    }
                                  }
                                },
                          child: Text(
                            c.submitting.value
                                ? 'Đang lưu kết quả…'
                                : c.currentIndex < c.questions.length - 1
                                ? 'Câu tiếp theo'
                                : 'Xem kết quả',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }
}
