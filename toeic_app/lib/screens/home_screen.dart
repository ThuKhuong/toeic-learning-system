// Giao diện trang chủ: thống kê, chọn kỹ năng và lịch sử gần đây.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/auth_controller.dart';
import '../controllers/home_controller.dart';
import '../ui/toeic_theme.dart';
import '../ui/toeic_widgets.dart';
import 'test_history_screen.dart';
import 'attempt_results_screen.dart';
import '../ui/ai_assessment_page.dart';
import '../core/api_client.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    // Lấy controller để đọc dữ liệu và gọi các thao tác của trang chủ.
    final c = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>()
        : Get.put(HomeController());
    final user = Get.find<AuthController>();
    return StudyScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const StudyBrand(),
        actions: [
          IconButton(
            tooltip: 'Lịch sử làm bài',
            onPressed: () => Get.to(() => const TestHistoryScreen()),
            icon: const Icon(Icons.history_rounded, size: 20),
          ),
          const SizedBox(width: 6),
        ],
      ),
      bottomNavigationBar: const StudyNavigation(selected: 0),
      // Kéo xuống để tải lại thống kê.
      body: RefreshIndicator(
        onRefresh: c.refreshDashboard,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: StudyPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Obx(
                        () => Text(
                          'Xin chào, ${user.user?['full_name'] ?? 'bạn'}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => Get.toNamed('/test'),
                      child: const Text('Bắt đầu luyện đề'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Hiện số bài hoàn thành và tổng phút luyện tập.
                Obx(() {
                  if (c.error.isNotEmpty) {
                    return Text(
                      c.error.value,
                      style: const TextStyle(color: ToeicColors.error),
                    );
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: StudyMetric(
                          value: c.loading.value
                              ? '—'
                              : '${c.completed.length}',
                          label: 'Bài đã hoàn thành',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StudyMetric(
                          value: c.loading.value ? '—' : '${c.minutes}',
                          label: 'Phút luyện tập',
                        ),
                      ),
                    ],
                  );
                }),
                const SizedBox(height: 20),
                Text(
                  'Luyện theo kỹ năng',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                // Các nút luyện theo Part được chia thành Listening và Reading.
                StudyAdaptiveGrid(
                  children: [
                    _skill(
                      context,
                      title: 'Listening (Part 1–4)',
                      parts: const [1, 2, 3, 4],
                    ),
                    _skill(
                      context,
                      title: 'Reading (Part 5–7)',
                      parts: const [5, 6, 7],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    dense: true,
                    onTap: () => Get.toNamed('/vocab-quiz'),
                    title: const Text(
                      'Trắc nghiệm từ vựng',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: ToeicColors.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    dense: true,
                    onTap: () => Get.to(() => const AiAssessmentPage()),
                    leading: const Icon(
                      Icons.analytics_outlined,
                      size: 20,
                      color: ToeicColors.teal,
                    ),
                    title: const Text(
                      'Đánh giá năng lực AI (7 Part)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Xem xếp hạng 7 Part và gợi ý ôn tập từ lịch sử làm bài',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: ToeicColors.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Lần luyện gần đây',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Get.to(() => const TestHistoryScreen()),
                      child: const Text('Tất cả'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Obx(() {
                  if (c.loading.value) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: LinearProgressIndicator(),
                    );
                  }
                  // Hiển thị tối đa 3 lượt hoàn thành từ danh sách đã tải.
                  final recent = c.completed.take(3).toList();
                  if (recent.isEmpty) {
                    return const Card(
                      child: StudyEmpty(
                        title: 'Chưa có lượt làm bài',
                      ),
                    );
                  }
                  return Column(
                    children: recent
                        .map(
                          (a) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                title: Text(
                                  a['test_name']?.toString() ??
                                      'Bài luyện TOEIC',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${studyDate(a['end_time'])} · ${a['total_correct']}/${a['total_questions']} câu đúng',
                                ),
                                trailing: a['toeic_estimated_total'] != null
                                    ? StudyTag(
                                        '${a['toeic_estimated_total']}/990',
                                      )
                                    : const Icon(
                                        Icons.chevron_right,
                                        size: 18,
                                        color: ToeicColors.muted,
                                      ),
                                onTap: () async {
                                  try {
                                    // Lấy kết quả chi tiết rồi mở màn hình xem lại bài.
                                    final result = await ApiClient().get(
                                      '/tests/attempts/${a['attempt_id']}/results',
                                    );
                                    Get.to(
                                      () => AttemptResultsScreen(
                                        result: Map<String, dynamic>.from(
                                          result,
                                        ),
                                      ),
                                    );
                                  } catch (_) {
                                    c.error.value =
                                        'Chưa tải được kết quả. Hãy thử lại trong Lịch sử.';
                                  }
                                },
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Tạo một nhóm nút Part và chuyển sang danh sách đề theo Part đã chọn.
  Widget _skill(
    BuildContext context, {
    required String title,
    required List<int> parts,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 10),
          Row(
            children: parts
                .map(
                  (part) => Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: part == parts.last ? 0 : 6,
                      ),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () =>
                            Get.toNamed('/test', arguments: {'part': part}),
                        child: Text(
                          'Part $part',
                          style: const TextStyle(
                            fontSize: 12,
                            color: ToeicColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    ),
  );
}
