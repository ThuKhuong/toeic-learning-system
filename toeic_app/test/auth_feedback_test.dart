import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:toeic_app/controllers/auth_controller.dart';
import 'package:toeic_app/core/api_client.dart';
import 'package:toeic_app/screens/login_screen.dart';
import 'package:toeic_app/screens/register_screen.dart';

class MemoryStorage implements GetStorage {
  final values = <String, dynamic>{};
  @override
  T? read<T>(String key) => values[key] as T?;
  @override
  Future<void> write(String key, dynamic value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuthApi implements ApiClient {
  ApiException? failure;
  @override
  Future<dynamic> post(String path, Map<String, dynamic> data) async {
    if (failure != null) throw failure!;
    if (path == '/auth/forgot-password') {
      return {'success': true, 'message': 'Đặt lại mật khẩu thành công'};
    }
    return {
      'token': 'test-token',
      'user': {'user_id': 1, 'email': data['email']},
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(() => Get.reset());

  Future<AuthController> mount(WidgetTester tester, FakeAuthApi api) async {
    final controller = Get.put(
      AuthController(apiClient: api, storage: MemoryStorage()),
      permanent: true,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: '/register',
        getPages: [
          GetPage(name: '/register', page: () => const RegisterScreen()),
          GetPage(name: '/login', page: () => const LoginScreen()),
          GetPage(
            name: '/home',
            page: () => const Scaffold(body: Text('Home')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets(
    'Successful registration shows message on login without snackbar overlay',
    (tester) async {
      final controller = await mount(tester, FakeAuthApi());
      expect(
        await controller.register(
          'learner@example.invalid',
          'password123',
          'Learner',
        ),
        true,
      );
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/login');
      expect(
        find.text('Đăng ký thành công! Vui lòng đăng nhập.'),
        findsOneWidget,
      );
      expect(controller.loginEmailController.text, 'learner@example.invalid');
      expect(tester.takeException(), isNull);
      expect(
        await controller.login('learner@example.invalid', 'password123'),
        true,
      );
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/home');
      expect(controller.isLoggedIn, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Duplicate email and network failures remain visible on registration form',
    (tester) async {
      final api = FakeAuthApi()
        ..failure = const ApiException('Email already in use', statusCode: 409);
      final controller = await mount(tester, api);
      expect(
        await controller.register(
          'learner@example.invalid',
          'password123',
          'Learner',
        ),
        false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Email đã tồn tại.'), findsOneWidget);
      expect(Get.currentRoute, '/register');
      api.failure = const ApiException('Connection error');
      expect(
        await controller.register(
          'learner@example.invalid',
          'password123',
          'Learner',
        ),
        false,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
      expect(controller.isLoading, false);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Forgot password dialog resets password and prefills login email',
    (tester) async {
      final api = FakeAuthApi();
      final controller = await mount(tester, api);
      Get.offNamed('/login');
      await tester.pumpAndSettle();

      expect(find.text('Quên mật khẩu?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('forgot-password-button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('forgot-email-input')),
        'learner@example.invalid',
      );
      await tester.enterText(
        find.byKey(const ValueKey('forgot-new-password-input')),
        'newpass123',
      );
      await tester.enterText(
        find.byKey(const ValueKey('forgot-confirm-password-input')),
        'newpass123',
      );
      await tester.tap(find.byKey(const ValueKey('forgot-submit-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Đặt lại mật khẩu thành công! Vui lòng đăng nhập.'),
        findsOneWidget,
      );
      expect(controller.loginEmailController.text, 'learner@example.invalid');
      expect(tester.takeException(), isNull);
    },
  );
}
