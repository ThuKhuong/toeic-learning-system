import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:get_storage/get_storage.dart';
import '../core/api_client.dart';
import '../core/api_config.dart';

// Lưu sự kiện học trên máy và gửi lại khi có kết nối, tách theo tài khoản và API.
// Hàng đợi này không dùng để cập nhật đáp án bài làm.
class LearningEventQueue {
  static LearningEventQueue? _shared;
  static LearningEventQueue get instance =>
      _shared ??= LearningEventQueue.forApp();
  final dynamic Function(String) read;
  final Future<void> Function(String, dynamic) write;
  final Future<dynamic> Function(String, Map<String, dynamic>) post;
  final int? Function() userId;
  final String Function() realm;
  final DateTime Function() now;
  final String Function() newId;
  final bool autoRetry;
  final _buffers = <String, Map<String, dynamic>>{};
  final _dirty = <String>{};
  final _listeners = <void Function(String)>[];
  Future<void> _disk = Future.value();
  Timer? _retry;
  bool _sending = false;
  bool _closed = false;
  int _failures = 0;
  String status = '';

  LearningEventQueue({
    required this.read,
    required this.write,
    required this.post,
    required this.userId,
    required this.realm,
    DateTime Function()? now,
    String Function()? newId,
    this.autoRetry = true,
  }) : now = now ?? DateTime.now,
       newId = newId ?? uuid;

  factory LearningEventQueue.forApp({ApiClient? api, GetStorage? storage}) {
    final box = storage ?? GetStorage();
    final client = api ?? ApiClient();
    return LearningEventQueue(
      read: box.read,
      write: box.write,
      post: client.post,
      userId: () {
        final user = box.read('user');
        return user is Map ? int.tryParse('${user['user_id']}') : null;
      },
      realm: () => resolveApiBaseUrl(storedBaseUrl: box.read('api_base_url')),
    );
  }

  static String uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  String _key(int id) =>
      'learning_events_v1_${base64Url.encode(utf8.encode(realm()))}_$id';
  Map<String, dynamic> _document(String key) => _buffers.putIfAbsent(key, () {
    final saved = read(key);
    if (saved is Map) {
      return Map<String, dynamic>.from(jsonDecode(jsonEncode(saved)));
    }
    return {
      'session_id': newId(),
      'sequence': 0,
      'events': <dynamic>[],
      'rejected': <dynamic>[],
    };
  });
  void addListener(void Function(String) listener) => _listeners.add(listener);
  void removeListener(void Function(String) listener) =>
      _listeners.remove(listener);
  void _message(String value) {
    status = value;
    for (final listener in List.of(_listeners)) {
      listener(value);
    }
  }

  // Gửi lại chậm dần khi lỗi, thời gian chờ tối đa 60 giây.
  void _schedule() {
    if (!autoRetry || _closed || _retry?.isActive == true) return;
    final seconds = min(60, 1 << min(_failures, 6));
    _retry = Timer(Duration(seconds: seconds), () {
      unawaited(flush());
    });
  }

  Future<void> _persist(String key) async {
    _dirty.add(key);
    await write(key, _document(key));
    _dirty.remove(key);
  }

  // Thêm sự kiện có mã riêng và thứ tự gửi, rồi ghi xuống máy.
  Future<void> enqueue(
    String type, {
    int? attemptId,
    int? questionId,
    String? lessonId,
    String? questionVersion,
    Map<String, dynamic> payload = const {},
  }) {
    final id = userId();
    if (id == null || _closed) return Future.value();
    final key = _key(id),
        eventId = newId(),
        timestamp = now().toUtc().toIso8601String();
    // Sao chép dữ liệu ngay để thao tác sau không đổi nội dung sự kiện cũ.
    final body = Map<String, dynamic>.from(jsonDecode(jsonEncode(payload)));
    _disk = _disk.catchError((_) {}).then((_) async {
      final doc = _document(key);
      final sequence = (doc['sequence'] as int) + 1;
      doc['sequence'] = sequence;
      (doc['events'] as List).add({
        'event_id': eventId,
        'user_id': id,
        'attempt_id': attemptId,
        'question_id': questionId,
        'lesson_id': lessonId,
        'event_type': type,
        'event_timestamp': timestamp,
        'event_payload': body,
        'question_version': questionVersion,
        'client_session_id': doc['session_id'],
        'client_sequence': sequence,
      });
      try {
        await _persist(key);
      } catch (_) {
        _message('Chưa ghi được sự kiện xuống máy; hãy giữ ứng dụng mở');
        _failures++;
        _schedule();
        return;
      }
      _message('Sự kiện đang chờ đồng bộ');
      _schedule();
    });
    return _disk;
  }

  Future<void> drainToDisk() => _disk;

  // Gửi tối đa 50 sự kiện mỗi đợt và đối chiếu phản hồi theo mã sự kiện.
  Future<void> flush() async {
    if (_closed || _sending) return;
    _retry?.cancel();
    _sending = true;
    try {
      await _disk;
      final id = userId();
      if (id == null) return;
      final key = _key(id), doc = _document(key);
      if (_dirty.contains(key)) await _persist(key);
      final pending = doc['events'] as List;
      if (pending.isEmpty) return;
      final batch = pending
          .take(50)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (userId() != id || _key(id) != key) return;
      final response = await post('/learning-events/batch', {'events': batch});
      if (response is! Map || response['results'] is! List) {
        throw StateError('Invalid event receipt');
      }
      final sentIds = batch.map((e) => e['event_id']).toSet();
      final receipts = response['results'] as List;
      final acknowledged = <dynamic>{};
      for (final raw in receipts) {
        if (raw is! Map || !sentIds.contains(raw['event_id'])) continue;
        if (raw['status'] == 'accepted' || raw['status'] == 'duplicate') {
          acknowledged.add(raw['event_id']);
        } else if (raw['status'] == 'rejected' &&
            [400, 403, 404, 409].contains(raw['code'])) {
          final original = batch.firstWhere(
            (e) => e['event_id'] == raw['event_id'],
          );
          (doc['rejected'] as List).add({
            'event': original,
            'receipt': Map<String, dynamic>.from(raw),
          });
          acknowledged.add(raw['event_id']);
        }
      }
      // Chỉ xóa sự kiện đã có phản hồi; ghi thay đổi theo cùng hàng đợi thêm mới.
      _disk = _disk.catchError((_) {}).then((_) async {
        pending.removeWhere(
          (event) => acknowledged.contains(event['event_id']),
        );
        await _persist(key);
      });
      await _disk;
      _failures = acknowledged.isEmpty ? _failures + 1 : 0;
      _message(
        (doc['rejected'] as List).isNotEmpty
            ? 'Có sự kiện cần kiểm tra; hồ sơ lỗi vẫn lưu trên máy'
            : pending.isEmpty
            ? 'Đã đồng bộ sự kiện'
            : 'Còn ${pending.length} sự kiện chờ đồng bộ',
      );
      if (pending.isNotEmpty) _schedule();
    } catch (_) {
      _failures++;
      _message('Sự kiện đang lưu trên máy — sẽ gửi lại');
      _schedule();
    } finally {
      _sending = false;
    }
  }

  // Đưa các sự kiện bị từ chối về hàng chờ để thử gửi lại.
  Future<void> retryRejected() async {
    await _disk;
    final id = userId();
    if (id == null) return;
    final key = _key(id), doc = _document(key);
    final rejected = doc['rejected'] as List;
    (doc['events'] as List).addAll(rejected.map((r) => r['event']));
    rejected.clear();
    await _persist(key);
    await flush();
  }

  Map<String, dynamic>? exportCurrentUserQueue() {
    final id = userId();
    return id == null
        ? null
        : Map<String, dynamic>.from(
            jsonDecode(jsonEncode(_document(_key(id)))),
          );
  }

  void dispose() {
    _closed = true;
    _retry?.cancel();
    _listeners.clear();
  }
}
