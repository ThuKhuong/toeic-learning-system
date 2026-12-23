import 'package:flutter/material.dart';

final studyMessengerKey = GlobalKey<ScaffoldMessengerState>();

void studyMessage(
  String title,
  String message, {
  Object? snackPosition,
  Color? backgroundColor,
  Color? colorText,
  Duration duration = const Duration(seconds: 4),
}) {
  final messenger = studyMessengerKey.currentState;
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(content: Text('$title: $message'), duration: duration),
  );
}
