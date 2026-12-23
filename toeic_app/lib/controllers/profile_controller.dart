// Lấy hồ sơ và tổng hợp số liệu từ các bài đã hoàn thành.
import 'package:get/get.dart';
import '../core/api_client.dart';
import 'auth_controller.dart';

class ProfileController extends GetxController {
  final _api = ApiClient();
  final error = ''.obs;
  final _isLoading = false.obs;
  final _userStats = <String, dynamic>{}.obs;
  final _recentActivity = <Map<String, dynamic>>[].obs;
  bool get isLoading => _isLoading.value;
  Map<String, dynamic> get userStats => _userStats;
  List<Map<String, dynamic>> get recentActivity => _recentActivity;
  int _number(dynamic value) => int.tryParse(value?.toString() ?? '') ?? 0;
  @override
  void onInit() {
    super.onInit();
    refreshProfile();
  }

  Future<void> loadUserStats() => refreshProfile();
  // Đọc hồ sơ, lịch sử làm bài rồi tính số bài, thời gian và tỷ lệ đúng.
  Future<void> refreshProfile() async {
    _isLoading.value = true;
    error.value = '';
    try {
      final profile = Map<String, dynamic>.from(await _api.get('/users/me'));
      final response = await _api.get(
        '/tests/attempts/user/${profile['user_id']}',
      );
      final attempts = (response as List)
          .map((a) => Map<String, dynamic>.from(a))
          .toList();
      // Bài đang làm dở không được đưa vào thống kê kết quả.
      final completed = attempts
          .where((a) => a['is_completed'] == true)
          .toList();
      final total = completed.fold<int>(
        0,
        (sum, a) => sum + _number(a['total_questions']),
      );
      final correct = completed.fold<int>(
        0,
        (sum, a) => sum + _number(a['total_correct']),
      );
      _userStats.assignAll({
        ...profile,
        'tests_completed': completed.length,
        'total_study_time': completed.fold<int>(
          0,
          (sum, a) => sum + _number(a['time_spent']),
        ),
        'accuracy_percentage': total == 0
            ? '0.0'
            : (correct * 100 / total).toStringAsFixed(1),
      });
      // Lấy tối đa 5 lượt hoàn thành để hiện hoạt động gần đây.
      _recentActivity.assignAll(
        completed
            .take(5)
            .map(
              (a) => {
                'activity_type': 'test',
                'description': a['test_name'],
                'created_at': a['end_time']?.toString() ?? '',
                'score': a['score'],
              },
            ),
      );
    } catch (_) {
      error.value = 'Không tải được hồ sơ. Hãy thử làm mới.';
    } finally {
      _isLoading.value = false;
    }
  }

  void logout() => Get.find<AuthController>().logout();
}
