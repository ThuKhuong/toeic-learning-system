// Hiện kết quả quiz và cho học lại các từ sai hoặc bỏ trống bằng flashcard.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/vocab_quiz_controller.dart';
import '../controllers/vocabulary_controller.dart';
import '../ui/result_page.dart';
import 'vocabulary_study_screen.dart';

class VocabQuizResultsScreen extends StatelessWidget {
  final VocabQuizController controller;
  const VocabQuizResultsScreen({super.key, required this.controller});
  @override
  Widget build(BuildContext context) {
    final details = controller.buildAnswerDetails();
    // Lấy mã các từ chưa trả lời đúng để tạo lượt ôn lại.
    final wrongIds = details
        .where((a) => a['is_correct'] != true)
        .map((a) => a['vocab_id'])
        .toList();
    return ResultPage(
      title: 'Ôn tập từ vựng',
      onBack: () => Get.offAllNamed('/vocabulary'),
      correct: details.where((a) => a['is_correct'] == true).length,
      total: details.length,
      minutes: controller.lastDurationMinutes,
      notice:
          'Đã lưu tiến độ từ vựng. Các từ sai hoặc bỏ trống được đưa vào mục “Cần ôn”.',
      actions: [
        SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Obx(
                () => controller.error.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          controller.error.value,
                          style: const TextStyle(color: Color(0xFFB91C1C)),
                        ),
                      ),
              ),
              Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: wrongIds.isEmpty
                            ? null
                            : () async {
                          await Get.to(
                            () => VocabularyStudyScreen(
                              title: 'Ôn từ sai và bỏ trống',
                              options: {'scope': 'all', 'vocab_ids': wrongIds},
                            ),
                          );
                          if (Get.isRegistered<VocabularyController>()) {
                            await Get.find<VocabularyController>()
                                .loadProgress();
                          }
                        },
                        icon: const Icon(Icons.style_outlined, size: 20),
                        label: const Text(
                          'Ôn từ sai và bỏ trống',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Obx(
                        () => OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            side: const BorderSide(color: Color(0xFF0F766E)),
                            foregroundColor: const Color(0xFF0F766E),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: controller.isLoading || wrongIds.isEmpty
                              ? null
                              : () async {
                                  final started = await controller
                                      .startQuizWithOptions({
                                        'scope': 'all',
                                        'vocab_ids': wrongIds,
                                      });
                                  if (started) Get.back();
                                },
                          icon: const Icon(Icons.refresh, size: 20),
                          label: Text(
                            controller.isLoading
                                ? 'Đang tạo quiz…'
                                : 'Quiz lại các từ này',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              InkWell(
                onTap: () => Get.offAllNamed('/vocabulary'),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_library_outlined,
                        size: 22,
                        color: Color(0xFF0F766E),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Về thư viện',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F766E),
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: Color(0xFF0F766E)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      answers: details
          .map(
            (a) => <String, dynamic>{
              ...a,
              'question_text': a['word'],
              'user_answer': a['selected_label'],
              'correct_answer': a['correct_label'],
            },
          )
          .toList(),
    );
  }
}
