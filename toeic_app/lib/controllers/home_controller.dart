// Lấy lịch sử làm bài và tính các số liệu cho trang chủ.
import 'package:get/get.dart';
import '../core/api_client.dart';
import 'auth_controller.dart';

class HomeController extends GetxController {
  final ApiClient api;
  HomeController({ApiClient? apiClient}) : api = apiClient ?? ApiClient();
  // Các biến .obs giúp giao diện cập nhật khi dữ liệu thay đổi.
  final loading = false.obs;
  final error = ''.obs;
  final attempts = <Map<String, dynamic>>[].obs;
  // Thống kê chỉ tính những lượt đã nộp bài.
  List<Map<String, dynamic>> get completed =>
      attempts.where((a) => a['is_completed'] == true).toList();
  // Cộng thời gian luyện tập của các lượt đã hoàn thành.
  int get minutes => completed.fold(
    0,
    (sum, a) => sum + (int.tryParse(a['time_spent'].toString()) ?? 0),
  );
  // Tải dữ liệu khi controller được khởi tạo.
  @override
  void onInit() {
    super.onInit();
    refreshDashboard();
  }

  // Gọi API theo tài khoản đang đăng nhập; cũng dùng khi kéo để làm mới.
  Future<void> refreshDashboard() async {
    loading.value = true;
    error.value = '';
    try {
      final id = Get.find<AuthController>().user?['user_id'];
      if (id == null) return;
      final data = await api.get('/tests/attempts/user/$id');
      attempts.assignAll(
        (data as List).map((a) => Map<String, dynamic>.from(a)),
      );
    } catch (_) {
      error.value = 'Chưa tải được tiến độ. Kéo xuống để thử lại.';
    } finally {
      loading.value = false;
    }
  }
}
