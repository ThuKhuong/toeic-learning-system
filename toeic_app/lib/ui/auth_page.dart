// Form dùng chung cho đăng nhập và đăng ký, đổi theo biến register.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/auth_controller.dart';
import 'toeic_theme.dart';
import 'toeic_widgets.dart';

class AuthPage extends StatefulWidget {
  final bool register;
  const AuthPage({super.key, this.register = false});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();

  bool get register => widget.register;

  @override
  Widget build(BuildContext context) {
    final c = Get.find<AuthController>();
    return StudyAuthFrame(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StudyBrand(),
            const SizedBox(height: 20),
            Text(
              register ? 'Tạo tài khoản' : 'Đăng nhập',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 18),
            // Kiểm tra dữ liệu nhập trước khi gọi AuthController.
            Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (register) ...[
                      TextFormField(
                        controller: c.registerUsernameController,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên',
                          prefixIcon: Icon(Icons.person_outline, size: 18),
                        ),
                        validator: (value) => (value?.trim().isEmpty ?? true)
                            ? 'Vui lòng nhập họ tên'
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: register
                          ? c.registerEmailController
                          : c.loginEmailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'ban@example.com',
                        prefixIcon: Icon(Icons.alternate_email, size: 18),
                      ),
                      validator: (value) =>
                          GetUtils.isEmail(value?.trim() ?? '')
                          ? null
                          : 'Vui lòng nhập email hợp lệ',
                    ),
                    const SizedBox(height: 12),
                    Obx(
                      () => TextFormField(
                        controller: register
                            ? c.registerPasswordController
                            : c.loginPasswordController,
                        obscureText: register
                            ? c.obscureRegisterPassword.value
                            : c.obscureLoginPassword.value,
                        autofillHints: [
                          register
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        textInputAction: register
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: (_) {
                          if (!register && !c.isLoading) {
                            c.loginWithForm();
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'Mật khẩu',
                          prefixIcon: const Icon(Icons.lock_outline, size: 18),
                          suffixIcon: IconButton(
                            tooltip: 'Hiện / ẩn mật khẩu',
                            onPressed: () => register
                                ? c.obscureRegisterPassword.toggle()
                                : c.obscureLoginPassword.toggle(),
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                        validator: (value) => (value?.length ?? 0) < 6
                            ? 'Mật khẩu tối thiểu 6 ký tự'
                            : null,
                      ),
                    ),
                    if (!register)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey('forgot-password-button'),
                          onPressed: () {
                            c.prepareForgotPasswordForm();
                            _showForgotPasswordDialog(context, c);
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Quên mật khẩu?',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    if (register) ...[
                      const SizedBox(height: 12),
                      Obx(
                        () => TextFormField(
                          controller: c.registerConfirmPasswordController,
                          obscureText: c.obscureRegisterConfirmPassword.value,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) {
                            if (!c.isLoading) c.registerWithForm();
                          },
                          decoration: InputDecoration(
                            labelText: 'Xác nhận mật khẩu',
                            prefixIcon: const Icon(
                              Icons.lock_outline,
                              size: 18,
                            ),
                            suffixIcon: IconButton(
                              tooltip: 'Hiện / ẩn mật khẩu',
                              onPressed:
                                  c.obscureRegisterConfirmPassword.toggle,
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                          validator: (value) =>
                              value != c.registerPasswordController.text ||
                                  (value?.isEmpty ?? true)
                              ? 'Mật khẩu không khớp'
                              : null,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Obx(() {
                      final message = register
                          ? c.registerMessage.value
                          : c.loginMessage.value;
                      final success =
                          !register && c.loginMessageIsSuccess.value;
                      if (message.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: success ? ToeicColors.mint : ToeicColors.peach,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          message,
                          key: ValueKey(
                            register ? 'register-feedback' : 'login-feedback',
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            color: success
                                ? ToeicColors.teal
                                : ToeicColors.error,
                          ),
                        ),
                      );
                    }),
                    Obx(
                      () => FilledButton(
                        onPressed: c.isLoading
                            ? null
                            : () => register
                                ? c.registerWithForm(_formKey)
                                : c.loginWithForm(_formKey),
                        child: c.isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(register ? 'Tạo tài khoản' : 'Đăng nhập'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.center,
                children: [
                  Text(
                    register ? 'Đã có tài khoản?' : 'Chưa có tài khoản?',
                    style: const TextStyle(
                      color: ToeicColors.muted,
                      fontSize: 13,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      if (register) {
                        c.loginMessage.value = '';
                        Get.offNamed('/login');
                      } else {
                        c.registerMessage.value = '';
                        Get.toNamed('/register');
                      }
                    },
                    child: Text(register ? 'Đăng nhập' : 'Đăng ký ngay'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Hộp thoại nhập email, mật khẩu mới và gửi yêu cầu đặt lại mật khẩu.
  void _showForgotPasswordDialog(BuildContext context, AuthController c) {
    final forgotFormKey = GlobalKey<FormState>();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: forgotFormKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Đặt lại mật khẩu',
                          style: Theme.of(dialogContext).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Nhập email tài khoản và mật khẩu mới để khôi phục quyền truy cập.',
                    style: TextStyle(color: ToeicColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('forgot-email-input'),
                    controller: c.forgotEmailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Email đã đăng ký',
                      hintText: 'ban@example.com',
                      prefixIcon: Icon(Icons.alternate_email, size: 18),
                    ),
                    validator: (value) =>
                        GetUtils.isEmail(value?.trim() ?? '')
                        ? null
                        : 'Vui lòng nhập email hợp lệ',
                  ),
                  const SizedBox(height: 12),
                  Obx(
                    () => TextFormField(
                      key: const ValueKey('forgot-new-password-input'),
                      controller: c.forgotNewPasswordController,
                      obscureText: c.obscureForgotNewPassword.value,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu mới',
                        prefixIcon: const Icon(Icons.lock_outline, size: 18),
                        suffixIcon: IconButton(
                          tooltip: 'Hiện / ẩn mật khẩu',
                          onPressed: c.obscureForgotNewPassword.toggle,
                          icon: const Icon(
                            Icons.visibility_outlined,
                            size: 18,
                          ),
                        ),
                      ),
                      validator: (value) => (value?.length ?? 0) < 6
                          ? 'Mật khẩu tối thiểu 6 ký tự'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Obx(
                    () => TextFormField(
                      key: const ValueKey('forgot-confirm-password-input'),
                      controller: c.forgotConfirmPasswordController,
                      obscureText: c.obscureForgotConfirmPassword.value,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Xác nhận mật khẩu mới',
                        prefixIcon: const Icon(Icons.lock_outline, size: 18),
                        suffixIcon: IconButton(
                          tooltip: 'Hiện / ẩn mật khẩu',
                          onPressed: c.obscureForgotConfirmPassword.toggle,
                          icon: const Icon(
                            Icons.visibility_outlined,
                            size: 18,
                          ),
                        ),
                      ),
                      validator: (value) =>
                          value != c.forgotNewPasswordController.text ||
                              (value?.isEmpty ?? true)
                          ? 'Mật khẩu xác nhận không khớp'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Obx(() {
                    final msg = c.forgotPasswordMessage.value;
                    if (msg.isEmpty) return const SizedBox.shrink();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ToeicColors.peach,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        msg,
                        key: const ValueKey('forgot-password-feedback'),
                        style: const TextStyle(
                          fontSize: 13,
                          color: ToeicColors.error,
                        ),
                      ),
                    );
                  }),
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Hủy'),
                      ),
                      Obx(
                        () => FilledButton(
                          key: const ValueKey('forgot-submit-button'),
                          onPressed: c.isResettingPassword
                              ? null
                              : () async {
                                  if (!(forgotFormKey.currentState
                                          ?.validate() ??
                                      false)) {
                                    return;
                                  }
                                  final ok = await c.resetPassword(
                                    c.forgotEmailController.text.trim(),
                                    c.forgotNewPasswordController.text,
                                  );
                                  if (ok && dialogContext.mounted) {
                                    Navigator.of(dialogContext).pop();
                                  }
                                },
                          child: c.isResettingPassword
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Lưu mật khẩu mới'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
