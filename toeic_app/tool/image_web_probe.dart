// Local browser verification: /?image=http%3A%2F%2Flocalhost%3A3000%2Fuploads%2F...
import 'package:flutter/material.dart';
import 'package:toeic_app/ui/study_network_image.dart';

void main() {
  final image = Uri.base.queryParameters['image'] ?? '';
  runApp(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Text('Part 1 browser image verification'),
                SizedBox(width: 600, child: StudyNetworkImage(url: image)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
