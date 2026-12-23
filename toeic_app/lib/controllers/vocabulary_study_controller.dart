// Quản lý phiên flashcard và lưu lựa chọn đã nhớ hoặc cần ôn lên backend.
import 'package:get/get.dart';
import '../core/api_client.dart';
import 'dart:async';
import '../services/learning_event_queue.dart';

class VocabularyStudyController {
  final ApiClient _api;
  final Map<String, dynamic> options;
  final LearningEventQueue? _events;
  VocabularyStudyController({
    ApiClient? apiClient,
    required this.options,
    LearningEventQueue? learningEvents,
  }) : _api = apiClient ?? ApiClient(),
       _events =
           learningEvents ??
           (apiClient == null ? LearningEventQueue.instance : null);

  // Ghi nhận thời điểm bắt đầu và hoàn thành phiên học.
  void _lesson(String type) {
    if (sessionId != null && _events != null) {
      unawaited(
        _events.enqueue(
          type,
          lessonId: 'vocabulary_study_session:$sessionId',
          payload: {
            'resource_type': 'vocabulary_study_session',
            'toeic_kc_lesson': false,
          },
        ),
      );
    }
  }

  final words = <Map<String, dynamic>>[].obs;
  final index = 0.obs;
  final knownCount = 0.obs;
  final loading = false.obs;
  final saving = false.obs;
  final revealed = false.obs;
  final completed = false.obs;
  final error = ''.obs;
  int? sessionId;

  Map<String, dynamic>? get currentWord =>
      index.value < words.length ? words[index.value] : null;

  // Cập nhật thẻ hiện tại và tiến độ từ phản hồi của server.
  void _apply(dynamic raw) {
    final data = Map<String, dynamic>.from(raw);
    sessionId = data['session_id'] as int?;
    words.assignAll(
      (data['words'] as List).map((w) => Map<String, dynamic>.from(w)),
    );
    index.value = data['current_index'] as int;
    knownCount.value = data['known_count'] as int;
    completed.value = data['completed'] == true;
    revealed.value = false;
  }

  // Mở phiên học theo bộ lọc đã chọn, hoặc tiếp tục phiên server trả về.
  Future<void> start() async {
    if (loading.value || saving.value) return;
    loading.value = true;
    error.value = '';
    try {
      _apply(await _api.post('/student/vocabulary/study/sessions', options));
      _lesson('LESSON_STARTED');
      if (completed.value) _lesson('LESSON_COMPLETED');
    } catch (_) {
      error.value =
          'Chưa mở được lượt học. Vui lòng kiểm tra kết nối và thử lại.';
    } finally {
      loading.value = false;
    }
  }

  // Chỉ gửi đánh giá sau khi lật thẻ; server xác nhận rồi mới đổi tiến độ.
  Future<void> rate(bool known) async {
    if (saving.value ||
        currentWord == null ||
        !revealed.value ||
        completed.value) {
      return;
    }
    saving.value = true;
    error.value = '';
    try {
      _apply(
        await _api.put('/student/vocabulary/study/sessions/$sessionId/card', {
          'vocab_id': currentWord!['vocab_id'],
          'known': known,
        }),
      );
      if (completed.value) _lesson('LESSON_COMPLETED');
    } on ApiException catch (e) {
      error.value = e.statusCode == 409
          ? 'Tiến độ đã thay đổi. Bấm tải lại để tiếp tục.'
          : 'Chưa lưu được thẻ này. Tiến độ đang giữ nguyên, bạn hãy thử lại.';
    } catch (_) {
      error.value =
          'Chưa lưu được thẻ này. Tiến độ đang giữ nguyên, bạn hãy thử lại.';
    } finally {
      saving.value = false;
    }
  }
}
