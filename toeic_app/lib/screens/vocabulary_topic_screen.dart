import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/vocabulary_controller.dart';
import '../ui/toeic_widgets.dart';

Future<void> editVocabularyTopic(
  BuildContext context,
  VocabularyController controller, {
  Map<String, dynamic>? topic,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _TopicDialog(controller: controller, topic: topic),
);

class _TopicDialog extends StatefulWidget {
  final VocabularyController controller;
  final Map<String, dynamic>? topic;
  const _TopicDialog({required this.controller, this.topic});
  @override
  State<_TopicDialog> createState() => _TopicDialogState();
}

class _TopicDialogState extends State<_TopicDialog> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.topic?['topic_name']?.toString() ?? '',
  );
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: Text(widget.topic == null ? 'Thêm chủ đề' : 'Sửa chủ đề'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Tên chủ đề'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nhập tên chủ đề.'
                  : null,
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: saving
              ? null
              : () async {
                  if (!form.currentState!.validate()) return;
                  setState(() {
                    saving = true;
                    error = null;
                  });
                  final message = await widget.controller.saveTopic(
                    name.text,
                    topicId: widget.topic == null
                        ? null
                        : int.parse('${widget.topic!['topic_id']}'),
                  );
                  if (!context.mounted) return;
                  if (message == null) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() {
                      saving = false;
                      error = message;
                    });
                  }
                },
          child: Text(saving ? 'Đang lưu…' : 'Lưu chủ đề'),
        ),
      ],
    ),
  );
}

class VocabularyTopicScreen extends StatefulWidget {
  final VocabularyController controller;
  const VocabularyTopicScreen({super.key, required this.controller});
  @override
  State<VocabularyTopicScreen> createState() => _VocabularyTopicScreenState();
}

class _VocabularyTopicScreenState extends State<VocabularyTopicScreen> {
  String? error;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chủ đề của tôi')),
    body: Obx(
      () => SingleChildScrollView(
        child: StudyPage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: widget.controller.editing.value
                    ? null
                    : () => editVocabularyTopic(context, widget.controller),
                icon: const Icon(Icons.add),
                label: const Text('Thêm chủ đề'),
              ),
              const SizedBox(height: 16),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (widget.controller.topics.isEmpty)
                const StudyEmpty(
                  title: 'Chưa có chủ đề',
                  message: 'Tạo chủ đề để sắp xếp các từ bạn muốn học.',
                ),
              for (final topic in widget.controller.topics)
                Card(
                  child: ListTile(
                    title: Text('${topic['topic_name']}'),
                    subtitle: Text('${topic['word_count'] ?? 0} từ'),
                    trailing: PopupMenuButton<String>(
                      enabled: !widget.controller.editing.value,
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await editVocabularyTopic(
                            context,
                            widget.controller,
                            topic: topic,
                          );
                        } else {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Xóa chủ đề?'),
                              content: const Text(
                                'Các từ trong chủ đề sẽ chuyển sang “Chưa có chủ đề” và vẫn giữ tiến độ học.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(false),
                                  child: const Text('Hủy'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(true),
                                  child: const Text('Xóa chủ đề'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed != true) return;
                          final message = await widget.controller.deleteTopic(
                            int.parse('${topic['topic_id']}'),
                          );
                          if (mounted) setState(() => error = message);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Sửa chủ đề')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Xóa chủ đề'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
