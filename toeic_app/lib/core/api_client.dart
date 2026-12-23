// Gửi yêu cầu HTTP đến backend và xử lý lỗi dùng chung cho ứng dụng.
import 'package:dio/dio.dart';
import 'package:get_storage/get_storage.dart';
import 'api_config.dart';

// Giữ thông báo và mã HTTP để controller biết cách báo lỗi.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

class ApiClient {
  late final Dio _dio;
  final GetStorage _storage;

  // Cấu hình địa chỉ backend và thời gian chờ kết nối, nhận dữ liệu.
  ApiClient({GetStorage? storage, Dio? dio})
    : _storage = storage ?? GetStorage() {
    final base = resolveApiBaseUrl(
      storedBaseUrl: _storage.read('api_base_url'),
    );
    _dio =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: base,
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 20),
            headers: {'Content-Type': 'application/json'},
          ),
        );
    _dio.options.baseUrl = base;

    // Kiểm tra phiên đăng nhập và gắn token trước khi gửi yêu cầu.
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final scope = options.extra['request_scope'] as Map<String, dynamic>;
          if (scope['token'] != _storage.read('auth_token') ||
              scope['user_id'] != _userId ||
              scope['realm'] != _realm ||
              scope['realm'] != base) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
                message:
                    'Tài khoản hoặc máy chủ đã đổi; giữ bản nháp và mở lại bài.',
              ),
            );
            return;
          }
          final token = scope['token'];
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        // Bỏ phản hồi cũ nếu tài khoản hoặc máy chủ đã đổi trong lúc chờ.
        onResponse: (response, handler) {
          final scope =
              response.requestOptions.extra['request_scope']
                  as Map<String, dynamic>;
          if (scope['token'] != _storage.read('auth_token') ||
              scope['user_id'] != _userId ||
              scope['realm'] != _realm) {
            handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                type: DioExceptionType.cancel,
                message: 'Bỏ qua phản hồi của phiên đăng nhập hoặc máy chủ cũ.',
              ),
            );
            return;
          }
          handler.next(response);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401 &&
              !error.requestOptions.path.startsWith('/auth/') &&
              error.requestOptions.extra['request_scope']?['token'] ==
                  _storage.read('auth_token') &&
              error.requestOptions.extra['request_scope']?['user_id'] ==
                  _userId &&
              error.requestOptions.extra['request_scope']?['realm'] == _realm) {
            // Server không chấp nhận phiên hiện tại thì xóa thông tin đăng nhập.
            _storage.remove('auth_token');
            _storage.remove('user');
          }
          handler.next(error);
        },
      ),
    );
  }

  dynamic get _userId {
    final user = _storage.read('user');
    return user is Map ? user['user_id'] : null;
  }

  String get _realm =>
      resolveApiBaseUrl(storedBaseUrl: _storage.read('api_base_url'));
  // Ghi lại tài khoản, token và máy chủ tại thời điểm tạo yêu cầu.
  Options _requestOptions() => Options(
    extra: {
      'request_scope': {
        'token': _storage.read('auth_token'),
        'user_id': _userId,
        'realm': _realm,
      },
    },
  );

  // GET dùng để lấy dữ liệu, có thể kèm bộ lọc qua queryParameters.
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get(
        path,
        queryParameters: queryParameters,
        options: _requestOptions(),
      );
      return response.data;
    } on DioException catch (e) {
      throw ApiException(_handleError(e), statusCode: e.response?.statusCode);
    }
  }

  // POST gửi dữ liệu để tạo tài nguyên hoặc thực hiện một thao tác.
  Future<dynamic> post(String path, Map<String, dynamic> data) async {
    try {
      final response = await _dio.post(
        path,
        data: data,
        options: _requestOptions(),
      );
      return response.data;
    } on DioException catch (e) {
      throw ApiException(_handleError(e), statusCode: e.response?.statusCode);
    }
  }

  // PUT gửi các thay đổi, như đáp án hoặc tiến độ bài làm.
  Future<dynamic> put(String path, Map<String, dynamic> data) async {
    try {
      final response = await _dio.put(
        path,
        data: data,
        options: _requestOptions(),
      );
      return response.data;
    } on DioException catch (e) {
      throw ApiException(_handleError(e), statusCode: e.response?.statusCode);
    }
  }

  // DELETE yêu cầu backend xóa tài nguyên theo đường dẫn.
  Future<dynamic> delete(String path) async {
    try {
      final response = await _dio.delete(path, options: _requestOptions());
      return response.data;
    } on DioException catch (e) {
      throw ApiException(_handleError(e), statusCode: e.response?.statusCode);
    }
  }

  // Đọc thông báo từ backend hoặc phân biệt lỗi mạng, hết thời gian chờ.
  String _handleError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return 'Connection timeout';
      case DioExceptionType.receiveTimeout:
        return 'Receive timeout';
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        final data = error.response?.data;
        String message;
        if (data is Map) {
          final map = Map<String, dynamic>.from(data);
          dynamic m = map['message'] ?? map['error'];
          if (m == null) {
            final errs = map['errors'];
            if (errs is List && errs.isNotEmpty) {
              final first = errs.first;
              if (first is Map) {
                m = first['msg'] ?? first['message'] ?? first.values.first;
              } else {
                m = first;
              }
            } else if (errs is Map && errs.isNotEmpty) {
              final key = errs.keys.first;
              final val = errs[key];
              if (val is List && val.isNotEmpty) {
                m = val.first;
              } else {
                m = val;
              }
            }
          }
          message = m?.toString() ?? 'Unknown error';
        } else if (data is String) {
          message = data;
        } else {
          message = 'Unknown error';
        }
        return 'Server error ($statusCode): $message';
      case DioExceptionType.cancel:
        return 'Request cancelled';
      case DioExceptionType.connectionError:
        return 'Connection error';
      default:
        return 'Network error: ${error.message}';
    }
  }
}
