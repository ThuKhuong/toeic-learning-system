// Giao diện hồ sơ, thống kê và lối vào lịch sử, đánh giá theo Part.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart' as dio;
import 'package:get_storage/get_storage.dart';
import '../core/api_config.dart';
import '../controllers/profile_controller.dart';
import '../ui/toeic_widgets.dart';
import '../ui/toeic_theme.dart';
import 'test_history_screen.dart';
import '../ui/ai_assessment_page.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final c = Get.find<ProfileController>();
  bool uploading = false;
  String get base =>
      resolveApiBaseUrl(storedBaseUrl: GetStorage().read('api_base_url'));

  // Chọn ảnh từ thư viện, gửi dạng multipart rồi tải lại hồ sơ.
  Future<void> upload() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1000,
      );
      if (file == null || !mounted) return;
      setState(() => uploading = true);
      final client = dio.Dio(
        dio.BaseOptions(
          baseUrl: base,
          headers: {
            'Authorization': 'Bearer ${GetStorage().read('auth_token')}',
          },
        ),
      );
      try {
        await client.post(
          '/users/me/avatar/upload',
          data: dio.FormData.fromMap({
            'avatar': dio.MultipartFile.fromBytes(
              await file.readAsBytes(),
              filename: file.name,
            ),
          }),
        );
      } finally {
        client.close();
      }
      await c.refreshProfile();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã cập nhật ảnh đại diện')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không tải được ảnh. Hãy thử lại.')),
        );
      }
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) => StudyScaffold(
    appBar: AppBar(title: const Text('Hồ sơ cá nhân')),
    bottomNavigationBar: const StudyNavigation(selected: 3),
    body: Obx(() {
      if (c.isLoading) return const Center(child: CircularProgressIndicator());
      if (c.error.value.isNotEmpty) {
        return StudyEmpty(
          title: 'Chưa tải được hồ sơ',
          message: c.error.value,
          onRetry: c.refreshProfile,
        );
      }
      final user = c.userStats;
      final name = '${user['full_name'] ?? 'Học viên'}';
      final avatar = user['avatar_url']?.toString();
      final avatarUrl = avatar == null || avatar.isEmpty
          ? null
          : avatar.startsWith('http')
          ? avatar
          : '${base.replaceFirst(RegExp(r'/api/?$'), '')}/${avatar.replaceFirst(RegExp(r'^/'), '')}';
      return RefreshIndicator(
        onRefresh: c.refreshProfile,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: StudyPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF7F4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFD6EFE9)),
                  ),
                  child: Row(
                    children: [
                      Semantics(
                        button: true,
                        label: 'Đổi ảnh đại diện',
                        child: InkWell(
                          onTap: uploading ? null : upload,
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                              width: 84,
                              height: 84,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 82,
                                    height: 82,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      border: Border.all(
                                        color: const Color(0xFFB7DDD5),
                                        width: 4,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x140F766E),
                                          blurRadius: 10,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: avatarUrl == null
                                          ? Center(
                                              child: Text(
                                                name.isEmpty
                                                    ? '?'
                                                    : name.characters.first
                                                          .toUpperCase(),
                                                style: const TextStyle(
                                                  fontSize: 28,
                                                  fontWeight: FontWeight.w700,
                                                  color: ToeicColors.teal,
                                                ),
                                              ),
                                            )
                                          : Image.network(
                                              avatarUrl,
                                              width: 74,
                                              height: 74,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                    Icons.person,
                                                    size: 34,
                                                    color: ToeicColors.teal,
                                                  ),
                                            ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF4E8D83),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x26000000),
                                            blurRadius: 4,
                                            offset: Offset(0, 1.5),
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: uploading
                                            ? const SizedBox(
                                                width: 11,
                                                height: 11,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 1.8,
                                                      color: Colors.white,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.photo_camera_outlined,
                                                size: 13,
                                                color: Colors.white,
                                              ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              textAlign: TextAlign.left,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: ToeicColors.ink,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user['email']?.toString() ?? '',
                              textAlign: TextAlign.left,
                              style: const TextStyle(
                                color: ToeicColors.muted,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      _stat(
                        Icons.check_circle_outline,
                        'Bài đã hoàn thành',
                        '${user['tests_completed'] ?? 0}',
                      ),
                      const Divider(height: 1),
                      _stat(
                        Icons.schedule_outlined,
                        'Thời gian luyện tập',
                        '${user['total_study_time'] ?? 0} phút',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.analytics_outlined, size: 20),
                        title: const Text('Đánh giá theo 7 Part'),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () => Get.to(() => const AiAssessmentPage()),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.history, size: 20),
                        title: const Text('Lịch sử làm bài'),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () => Get.to(() => const TestHistoryScreen()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Đăng xuất?'),
                          content: const Text(
                            'Bạn có thể đăng nhập lại để tiếp tục luyện tập.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Ở lại'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Đăng xuất'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) c.logout();
                    },
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Đăng xuất'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }),
  );

  Widget _stat(IconData icon, String label, String value) => ListTile(
    dense: true,
    leading: Icon(icon, color: ToeicColors.teal, size: 20),
    title: Text(label),
    trailing: Text(
      value,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
    ),
  );
}
