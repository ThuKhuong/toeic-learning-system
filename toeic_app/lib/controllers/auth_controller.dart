// Xử lý đăng nhập, đăng ký, đặt lại mật khẩu và phiên người dùng.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import '../core/api_client.dart';

class AuthController extends GetxController {
  AuthController({ApiClient? apiClient, GetStorage? storage})
    : _apiClient = apiClient ?? ApiClient(),
      _storage = storage ?? GetStorage();
  final ApiClient _apiClient;
  final GetStorage _storage;
  final loginMessage = ''.obs;
  final registerMessage = ''.obs;
  final loginMessageIsSuccess = false.obs;

  // Trạng thái đăng nhập để giao diện theo dõi bằng GetX.
  final _isLoading = false.obs;
  final _user = Rxn<Map<String, dynamic>>();
  final _isLoggedIn = false.obs;

  // Dữ liệu và kiểm tra form đăng nhập.
  final loginFormKey = GlobalKey<FormState>();
  final loginEmailController = TextEditingController();
  final loginPasswordController = TextEditingController();
  final obscureLoginPassword = true.obs;

  // Dữ liệu và kiểm tra form đăng ký.
  final registerFormKey = GlobalKey<FormState>();
  final registerUsernameController = TextEditingController();
  final registerEmailController = TextEditingController();
  final registerPasswordController = TextEditingController();
  final registerConfirmPasswordController = TextEditingController();
  final obscureRegisterPassword = true.obs;
  final obscureRegisterConfirmPassword = true.obs;

  // Dữ liệu cho hộp thoại đặt lại mật khẩu.
  final forgotPasswordFormKey = GlobalKey<FormState>();
  final forgotEmailController = TextEditingController();
  final forgotNewPasswordController = TextEditingController();
  final forgotConfirmPasswordController = TextEditingController();
  final obscureForgotNewPassword = true.obs;
  final obscureForgotConfirmPassword = true.obs;
  final forgotPasswordMessage = ''.obs;
  final _isResettingPassword = false.obs;

  // Các trạng thái được màn hình đọc để hiển thị.
  bool get isLoading => _isLoading.value;
  bool get isResettingPassword => _isResettingPassword.value;
  Map<String, dynamic>? get user => _user.value;
  bool get isLoggedIn => _isLoggedIn.value;

  @override
  void onInit() {
    super.onInit();
    checkAuthStatus();
  }

  // Khôi phục thông tin đã lưu trên máy; bước này chưa xác minh với server.
  void checkAuthStatus() {
    final token = _storage.read('auth_token');
    final userData = _storage.read('user');

    if (token != null && userData != null) {
      _user.value = Map<String, dynamic>.from(userData);
      _isLoggedIn.value = true;
    }
  }

  // Gọi /users/me để kiểm tra token trước khi tự động vào trang chủ.
  Future<bool> verifyTokenAndAutoLogin() async {
    final token = _storage.read('auth_token');
    if (token == null) return false;
    try {
      final response = await _apiClient.get('/users/me');
      if (response is! Map || response['user_id'] == null) return false;
      final profile = Map<String, dynamic>.from(response);
      await _storage.write('user', profile);
      _user.value = profile;
      _isLoggedIn.value = true;
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _storage.remove('auth_token');
        await _storage.remove('user');
      }
      _user.value = null;
      _isLoggedIn.value = false;
      return false;
    } catch (_) {
      _isLoggedIn.value = false;
      return false;
    }
  }

  // Đổi mã lỗi API thành thông báo phù hợp cho form.
  String _authError(Object error, {bool registering = false}) {
    if (error is ApiException) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        return 'Email hoặc mật khẩu không đúng.';
      }
      if (error.statusCode == 409 && registering) return 'Email đã tồn tại.';
      if (error.statusCode == null) {
        return 'Không kết nối được máy chủ. Kiểm tra backend và kết nối USB/Wi-Fi.';
      }
      if ((error.statusCode ?? 0) >= 500) {
        return 'Máy chủ gặp lỗi. Vui lòng thử lại sau.';
      }
    }
    return error.toString();
  }

  // Gửi thông tin đăng nhập, lưu token và hồ sơ rồi chuyển sang trang chủ.
  Future<bool> login(String email, String password) async {
    loginMessage.value = '';
    loginMessageIsSuccess.value = false;
    if (_isLoading.value) return false;
    _isLoading.value = true;
    try {
      final response = await _apiClient.post('/auth/login', {
        'email': email.trim(),
        'password': password,
      });
      if (response is! Map ||
          response['token'] is! String ||
          response['user'] is! Map ||
          response['user']['user_id'] == null) {
        throw const ApiException(
          'Phản hồi đăng nhập không hợp lệ.',
          statusCode: 502,
        );
      }
      final profile = Map<String, dynamic>.from(response['user']);
      await _storage.write('auth_token', response['token']);
      await _storage.write('user', profile);
      _user.value = profile;
      _isLoggedIn.value = true;
      Get.offAllNamed('/home');
      return true;
    } catch (e) {
      loginMessage.value = _authError(e);
      loginMessageIsSuccess.value = false;
      return false;
    } finally {
      _isLoading.value = false;
    }
  }

  // Tạo tài khoản và điền sẵn email để người học đăng nhập sau khi đăng ký.
  Future<bool> register(String email, String password, String fullName) async {
    registerMessage.value = '';
    if (_isLoading.value) return false;
    _isLoading.value = true;
    try {
      final response = await _apiClient.post('/auth/register', {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'role': 'STUDENT',
      });
      if (response is! Map ||
          response['user'] is! Map ||
          response['user']['user_id'] == null) {
        throw const ApiException(
          'Phản hồi đăng ký không hợp lệ.',
          statusCode: 502,
        );
      }
      loginEmailController.text = email.trim();
      loginMessage.value = 'Đăng ký thành công! Vui lòng đăng nhập.';
      loginMessageIsSuccess.value = true;
      registerPasswordController.clear();
      registerConfirmPasswordController.clear();
      Get.offAllNamed('/login');
      return true;
    } catch (e) {
      registerMessage.value = _authError(e, registering: true);
      return false;
    } finally {
      _isLoading.value = false;
    }
  }

  // Xóa phiên trên máy và quay về màn hình đăng nhập.
  Future<void> logout() async {
    await _storage.remove('auth_token');
    await _storage.remove('user');
    _user.value = null;
    _isLoggedIn.value = false;

    loginMessage.value = 'Đăng xuất thành công!';
    loginMessageIsSuccess.value = true;

    Get.offAllNamed('/login');
  }

  // Chỉ gọi đăng nhập khi các trường trong form hợp lệ.
  void loginWithForm([GlobalKey<FormState>? formKey]) {
    final state = (formKey ?? loginFormKey).currentState;
    if (state != null && state.validate()) {
      final email = loginEmailController.text.trim();
      final password = loginPasswordController.text;
      login(email, password);
    }
  }

  // Kiểm tra form và mật khẩu nhập lại trước khi gọi đăng ký.
  void registerWithForm([GlobalKey<FormState>? formKey]) {
    final state = (formKey ?? registerFormKey).currentState;
    if (state != null && state.validate()) {
      final username = registerUsernameController.text.trim();
      final email = registerEmailController.text.trim();
      final password = registerPasswordController.text;
      final confirmPassword = registerConfirmPasswordController.text;

      if (password != confirmPassword) {
        registerMessage.value = 'Mật khẩu không khớp';
        return;
      }

      register(email, password, username);
    }
  }

  // Điền email hiện tại và xóa dữ liệu cũ khi mở hộp thoại đặt lại mật khẩu.
  void prepareForgotPasswordForm() {
    forgotPasswordMessage.value = '';
    forgotEmailController.text = loginEmailController.text.trim();
    forgotNewPasswordController.clear();
    forgotConfirmPasswordController.clear();
    obscureForgotNewPassword.value = true;
    obscureForgotConfirmPassword.value = true;
  }

  // Gửi yêu cầu đặt lại mật khẩu và giữ email để đăng nhập lại.
  Future<bool> resetPassword(String email, String newPassword) async {
    forgotPasswordMessage.value = '';
    if (_isResettingPassword.value) return false;
    _isResettingPassword.value = true;
    try {
      final response = await _apiClient.post('/auth/forgot-password', {
        'email': email.trim(),
        'newPassword': newPassword,
      });
      if (response is! Map || response['success'] != true) {
        throw const ApiException(
          'Không thể đặt lại mật khẩu lúc này.',
          statusCode: 502,
        );
      }
      loginEmailController.text = email.trim();
      loginPasswordController.clear();
      loginMessage.value = 'Đặt lại mật khẩu thành công! Vui lòng đăng nhập.';
      loginMessageIsSuccess.value = true;
      forgotNewPasswordController.clear();
      forgotConfirmPasswordController.clear();
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        forgotPasswordMessage.value = 'Email chưa được đăng ký trong hệ thống.';
      } else if (e.statusCode == 400) {
        forgotPasswordMessage.value = e.message;
      } else {
        forgotPasswordMessage.value = _authError(e);
      }
      return false;
    } catch (e) {
      forgotPasswordMessage.value = _authError(e);
      return false;
    } finally {
      _isResettingPassword.value = false;
    }
  }

  // Giải phóng các ô nhập liệu khi controller đóng.
  @override
  void onClose() {
    loginEmailController.dispose();
    loginPasswordController.dispose();
    registerUsernameController.dispose();
    registerEmailController.dispose();
    registerPasswordController.dispose();
    registerConfirmPasswordController.dispose();
    forgotEmailController.dispose();
    forgotNewPasswordController.dispose();
    forgotConfirmPasswordController.dispose();
    super.onClose();
  }
}
