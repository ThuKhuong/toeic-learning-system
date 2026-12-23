import 'package:get_storage/get_storage.dart';
import '../core/api_client.dart';

class AuthService {
  final ApiClient _apiClient = ApiClient();
  final GetStorage _storage = GetStorage();

  Future<Map<String, dynamic>?> login(String email, String password) async {
    try {
      final response = await _apiClient.post('/auth/login', {
        'email': email,
        'password': password,
      });

      if (response is Map && response['token'] != null) {
        await _storage.write('auth_token', response['token']);

        // Safe casting for user data
        final userData = response['user'] ?? {};
        if (userData is Map) {
          final userMap = Map<String, dynamic>.from(userData);
          await _storage.write('user', userMap);
          return userMap;
        }
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> register(
    String email,
    String password,
    String fullName,
  ) async {
    try {
      final response = await _apiClient.post('/auth/register', {
        'email': email,
        'password': password,
        'full_name': fullName,
        'role': 'STUDENT',
      });

      if (response is Map &&
          (response['success'] == true ||
              response['token'] != null ||
              response['user'] != null)) {
        // Save user data if registration successful
        final userData = response['user'] ?? {};
        if (userData is Map) {
          final userMap = Map<String, dynamic>.from(userData);
          await _storage.write(
            'auth_token',
            'reg_token_${DateTime.now().millisecondsSinceEpoch}',
          );
          await _storage.write('user', userMap);
        }
        return Map<String, dynamic>.from(response);
      }

      return response is Map ? Map<String, dynamic>.from(response) : null;
    } catch (e) {
      rethrow;
    }
  }

  Future<void> logout() async {
    await _storage.remove('auth_token');
    await _storage.remove('user');
  }

  bool get isLoggedIn => _storage.read('auth_token') != null;

  Map<String, dynamic>? get currentUser {
    final userData = _storage.read('user');
    if (userData is Map) {
      return Map<String, dynamic>.from(userData);
    }
    return null;
  }

  /// Fetch latest user profile from backend using stored JWT
  Future<Map<String, dynamic>?> fetchUserProfile() async {
    try {
      final response = await _apiClient.get('/users/me');
      if (response is Map) {
        final profile = Map<String, dynamic>.from(response);

        await _storage.write('user', profile);
        return profile;
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }
}
