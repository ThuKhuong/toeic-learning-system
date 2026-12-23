import 'package:flutter/material.dart';
import '../ui/auth_page.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});
  @override
  Widget build(BuildContext context) => const AuthPage(register: true);
}
