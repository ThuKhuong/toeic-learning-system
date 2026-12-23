import '../core/api_client.dart';
import 'package:get_storage/get_storage.dart';

class AuthRepository {
  final ApiClient _api = ApiClient();
  final box = GetStorage();

  /// Đăng nhập: gửi email + password lên API, nhận về token và lưu vào storage
  Future<bool> login(String email, String password) async {
    final data = await _api.post("/auth/login", {
      "email": email,
      "password": password,
    });

    if (data["token"] != null) {
      box.write("token", data["token"]); // lưu token vào local storage
      box.write("role", data["role"]);
      return true;
    }
    return false;
  }

  /// Đăng ký: gửi email + password, backend tạo user mới
  Future<bool> register(String email, String password) async {
    final data = await _api.post("/auth/register", {
      "email": email,
      "password": password,
    });

    // nếu backend trả về user_id thì coi như đăng ký thành công
    return data["user_id"] != null;
  }

  /// Lấy token hiện tại (nếu có)
  String? getToken() {
    return box.read("token");
  }

  /// Xoá token để logout
  Future<void> logout() async {
    await box.remove("token");
  }
}
