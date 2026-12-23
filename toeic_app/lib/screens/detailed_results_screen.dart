import 'package:flutter/material.dart';
import '../controllers/test_controller.dart';
import '../ui/result_page.dart';

class DetailedResultsScreen extends StatelessWidget {
  final List<Map<String, dynamic>> questions;
  final Map<int, String> selectedAnswers;
  final TestController controller;
  const DetailedResultsScreen({
    super.key,
    required this.questions,
    required this.selectedAnswers,
    required this.controller,
  });
  @override
  Widget build(BuildContext context) {
    final answers = questions
        .asMap()
        .entries
        .map(
          (entry) => <String, dynamic>{
            ...entry.value,
            'user_answer': selectedAnswers[entry.key],
            'is_correct':
                selectedAnswers[entry.key] != null &&
                selectedAnswers[entry.key] == entry.value['correct_answer'],
          },
        )
        .toList();
    return ResultPage(
      title: 'Chi tiết bài làm',
      correct: answers.where((a) => a['is_correct'] == true).length,
      total: answers.length,
      minutes: 0,
      answers: answers,
    );
  }
}
