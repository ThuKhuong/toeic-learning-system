// Chuyển dữ liệu kết quả từ API sang giao diện ResultPage dùng chung.
import 'package:flutter/material.dart';
import '../ui/result_page.dart';
import '../ui/toeic_widgets.dart';
import '../ui/ai_assessment_page.dart';
import 'package:get/get.dart';
import '../controllers/test_controller.dart';

class AttemptResultsScreen extends StatelessWidget {
  final Map<String, dynamic> result;
  const AttemptResultsScreen({super.key, required this.result});
  @override
  Widget build(BuildContext context) {
    final attempt = Map<String, dynamic>.from(result['attempt'] ?? {});
    return ResultPage(
      actions: [
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AiAssessmentPage()),
          ),
          icon: const Icon(Icons.insights_outlined),
          label: const Text('Đánh giá theo 7 Part'),
        ),
      ],
      // Mở danh sách đề theo Part, tránh bỏ ngang bài đang làm.
      onPracticePart: (part) {
        if (Get.isRegistered<TestController>()) {
          final controller = Get.find<TestController>();
          if (controller.isTestActive) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Hãy hoàn tất bài đang làm trước khi chọn bài luyện mới.',
                ),
              ),
            );
            return;
          }
          controller.setFilter(part);
        }
        Get.toNamed(
          '/test',
          arguments: {'part': part},
          preventDuplicates: false,
        );
      },
      grading: result['grading'] is Map
          ? Map<String, dynamic>.from(result['grading'])
          : null,
      title: attempt['test_name']?.toString() ?? 'Bài luyện TOEIC',
      correct: studyInt(attempt['total_correct']),
      total: studyInt(attempt['total_questions']),
      minutes: studyInt(attempt['time_spent']),
      answers: (result['answers'] as List? ?? [])
          .map((a) => Map<String, dynamic>.from(a))
          .toList(),
    );
  }
}
