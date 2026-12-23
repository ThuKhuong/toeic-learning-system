// Danh sách bài đã làm và bài dở để xem kết quả hoặc tiếp tục làm.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../core/api_client.dart';
import '../controllers/auth_controller.dart';
import '../ui/toeic_widgets.dart';
import '../ui/toeic_theme.dart';
import 'attempt_results_screen.dart';
import 'test_screen.dart';

class TestHistoryScreen extends StatefulWidget {
  const TestHistoryScreen({super.key});
  @override
  State<TestHistoryScreen> createState() => _TestHistoryScreenState();
}

class _TestHistoryScreenState extends State<TestHistoryScreen> {
  final api = ApiClient();
  List<Map<String, dynamic>> attempts = [];
  bool loading = true;
  String? error;
  String filter = 'all';
  @override
  void initState() {
    super.initState();
    load();
  }

  // Lấy lịch sử của tài khoản hiện tại và xếp lượt mới nhất lên trước.
  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final id = Get.find<AuthController>().user?['user_id'];
      final response = await api.get('/tests/attempts/user/$id');
      if (!mounted) return;
      attempts =
          (response as List).map((a) => Map<String, dynamic>.from(a)).toList()
            ..sort(
              (a, b) => '${b['start_time']}'.compareTo('${a['start_time']}'),
            );
    } catch (_) {
      error = 'Không tải được lịch sử. Vui lòng thử lại.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // Lấy kết quả một lượt đã nộp rồi mở màn hình xem lại.
  Future<void> view(Map<String, dynamic> attempt) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await api.get(
        '/tests/attempts/${attempt['attempt_id']}/results',
      );
      if (mounted) {
        Get.to(
          () => AttemptResultsScreen(result: Map<String, dynamic>.from(result)),
        );
      }
    } catch (_) {
      error = 'Không tải được kết quả bài thi.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lịch sử luyện đề')),
    body: RefreshIndicator(
      onRefresh: load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: StudyPage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final item in const [
                    ('all', 'Tất cả'),
                    ('done', 'Đã hoàn thành'),
                    ('pending', 'Đang làm'),
                  ])
                    ChoiceChip(
                      label: Text(item.$2),
                      selected: filter == item.$1,
                      onSelected: (_) => setState(() => filter = item.$1),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (loading)
                const Center(child: CircularProgressIndicator())
              else if (error != null)
                StudyEmpty(
                  title: 'Chưa tải được dữ liệu',
                  message: error!,
                  onRetry: load,
                )
              else if (filtered.isEmpty)
                const StudyEmpty(
                  title: 'Chưa có bài luyện',
                )
              else
                ...filtered.map((a) {
                  final done = a['is_completed'] == true;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: done
                            ? () => view(a)
                            : () async {
                                await Get.to(
                                  () => TestScreen(
                                    attemptId: studyInt(a['attempt_id']),
                                  ),
                                );
                                if (mounted) await load();
                              },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  StudyTag(
                                    done ? 'Đã hoàn thành' : 'Đang làm',
                                    color: done
                                        ? ToeicColors.teal
                                        : ToeicColors.coral,
                                    background: done
                                        ? ToeicColors.mint
                                        : ToeicColors.peach,
                                  ),
                                  const SizedBox(width: 8),
                                  if (done &&
                                      a['toeic_estimated_total'] != null)
                                    StudyTag(
                                      'TOEIC ước tính: ${a['toeic_estimated_total']}/990',
                                    ),
                                  const Spacer(),
                                  Text(
                                    studyDate(a['start_time']),
                                    style: const TextStyle(
                                      color: ToeicColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${a['test_name'] ?? 'Bài luyện TOEIC'}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (done) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${studyInt(a['total_correct'])}/${studyInt(a['total_questions'])} câu đúng · ${studyInt(a['time_spent'])} phút',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: ToeicColors.muted,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      size: 18,
                                      color: ToeicColors.muted,
                                    ),
                                  ],
                                ),
                              ],
                              if (!done) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Đã trả lời ${studyInt(a['answered_count'])}/${studyInt(a['total_questions'])} câu',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: () async {
                                        await Get.to(
                                          () => TestScreen(
                                            attemptId: studyInt(
                                              a['attempt_id'],
                                            ),
                                          ),
                                        );
                                        if (mounted) await load();
                                      },
                                      icon: const Icon(
                                        Icons.play_arrow,
                                        size: 16,
                                      ),
                                      label: const Text('Tiếp tục làm'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    ),
  );
  // Lọc danh sách theo trạng thái người học chọn.
  List<Map<String, dynamic>> get filtered => attempts
      .where(
        (a) =>
            filter == 'all' ||
            (filter == 'done'
                ? a['is_completed'] == true
                : a['is_completed'] != true),
      )
      .toList();
}
