import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toeic_app/core/api_config.dart';

void main() {
  test('Local web uses dev backend port 3000 even on an Android browser', () {
    final base = resolveApiBaseUrl(
      configuredBaseUrl: '',
      isWeb: true,
      platform: TargetPlatform.android,
      webPageUri: Uri.parse('http://localhost:5175/login'),
    );
    expect(base, 'http://localhost:3000/api');
    expect(
      resolveMediaUrl('/uploads/imports/test/1.png', apiBaseUrl: base),
      'http://localhost:3000/uploads/imports/test/1.png',
    );
  });
  test('Native Android retains emulator backend address', () {
    expect(
      resolveApiBaseUrl(
        configuredBaseUrl: '',
        isWeb: false,
        platform: TargetPlatform.android,
      ),
      'http://10.0.2.2:3000/api',
    );
  });
  test('API and media honor configured and stored backend addresses', () {
    expect(
      resolveApiBaseUrl(
        configuredBaseUrl: 'https://example.org/api',
        storedBaseUrl: 'http://localhost:3000/api',
      ),
      'https://example.org/api',
    );
    final base = resolveApiBaseUrl(
      configuredBaseUrl: '',
      storedBaseUrl: 'http://192.168.1.8:3000/api/',
    );
    expect(
      resolveMediaUrl('uploads/1.png', apiBaseUrl: base),
      'http://192.168.1.8:3000/uploads/1.png',
    );
    expect(
      resolveApiBaseUrl(configuredBaseUrl: '', storedBaseUrl: '', isWeb: true),
      'http://localhost:3000/api',
    );
  });
  test(
    'Web on a phone uses the web server LAN host instead of phone localhost',
    () {
      final base = resolveApiBaseUrl(
        configuredBaseUrl: '',
        isWeb: true,
        platform: TargetPlatform.android,
        webPageUri: Uri.parse('http://192.168.0.103:5175/'),
      );
      expect(base, 'http://192.168.0.103:3000/api');
      expect(
        resolveMediaUrl('/uploads/1.png', apiBaseUrl: base),
        'http://192.168.0.103:3000/uploads/1.png',
      );
    },
  );
  test(
    'Retired dev URL in storage or dart-define resolves to canonical API',
    () {
      for (final configured in [true, false]) {
        expect(
          resolveApiBaseUrl(
            configuredBaseUrl: configured ? 'http://localhost:3001/api' : '',
            storedBaseUrl: configured ? null : 'http://localhost:3001/api',
            isWeb: true,
          ),
          'http://localhost:3000/api',
        );
      }
    },
  );
  test('Physical-device hostname and path survive dev endpoint migration', () {
    expect(
      canonicalApiBaseUrl('http://192.168.0.103:3001/api/'),
      'http://192.168.0.103:3000/api/',
    );
    expect(
      canonicalApiBaseUrl('http://127.0.0.1:3001/api'),
      'http://127.0.0.1:3000/api',
    );
    expect(
      canonicalApiBaseUrl('https://example.org/api'),
      'https://example.org/api',
    );
  });
  test('Absolute image addresses and empty paths remain intact', () {
    const base = 'http://localhost:3000/api';
    for (final value in [
      'https://cdn.example.org/1.png',
      'data:image/png;base64,abc',
      'blob:http://localhost/image',
    ]) {
      expect(resolveMediaUrl(value, apiBaseUrl: base), value);
    }
    expect(resolveMediaUrl(null, apiBaseUrl: base), '');
  });
}
