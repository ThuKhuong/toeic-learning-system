// Chọn địa chỉ backend và ghép URL ảnh, audio theo môi trường chạy.
import 'package:flutter/foundation.dart';

// Đưa cấu hình cổng phát triển cũ 3001 về cổng 3000 đang dùng.
String canonicalApiBaseUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.port == 3001) {
    return uri.replace(port: 3000).toString();
  }
  return value.trim();
}

// Ưu tiên cấu hình lúc chạy, rồi địa chỉ đã lưu, cuối cùng là mặc định theo nền tảng.
String resolveApiBaseUrl({
  dynamic storedBaseUrl,
  String configuredBaseUrl = const String.fromEnvironment('API_BASE_URL'),
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Uri? webPageUri,
}) {
  if (configuredBaseUrl.trim().isNotEmpty) {
    return canonicalApiBaseUrl(configuredBaseUrl);
  }
  if (storedBaseUrl is String && storedBaseUrl.trim().isNotEmpty) {
    return canonicalApiBaseUrl(storedBaseUrl);
  }
  if (!isWeb && (platform ?? defaultTargetPlatform) == TargetPlatform.android) {
    return 'http://10.0.2.2:3000/api';
  }
  if (isWeb) {
    final page = webPageUri ?? Uri.base;
    if ((page.scheme == 'http' || page.scheme == 'https') &&
        page.host.isNotEmpty) {
      return Uri(
        scheme: page.scheme,
        host: page.host,
        port: 3000,
        path: '/api',
      ).toString();
    }
  }
  return 'http://localhost:3000/api';
}

// Giữ nguyên URL đầy đủ; đường dẫn tương đối được ghép với máy chủ API.
String resolveMediaUrl(dynamic value, {required String apiBaseUrl}) {
  final path = value?.toString().trim() ?? '';
  if (path.isEmpty ||
      RegExp(r'^(https?:|data:|blob:)', caseSensitive: false).hasMatch(path)) {
    return path;
  }
  return Uri.parse(
    apiBaseUrl,
  ).resolve(path.startsWith('/') ? path : '/$path').toString();
}
