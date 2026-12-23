// Quản lý sổ từ, chủ đề, tiến độ học và phát âm từ vựng.
import '../ui/study_message.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:dio/dio.dart';
import 'package:audio_session/audio_session.dart';
import '../core/api_client.dart';

class VocabularyController extends GetxController {
  final ApiClient _apiClient;
  final bool enableAudio;
  VocabularyController({ApiClient? apiClient, this.enableAudio = true})
    : _apiClient = apiClient ?? ApiClient();
  AudioPlayer? _playerInstance;
  FlutterTts? _ttsInstance;
  AudioPlayer get _audioPlayer => _playerInstance ??= AudioPlayer();
  FlutterTts get _flutterTts => _ttsInstance ??= FlutterTts();

  // Dữ liệu và trạng thái dùng cho màn hình sổ từ.
  final _isLoading = false.obs;
  final _vocabularies = <Map<String, dynamic>>[].obs;
  final _groupedVocabularies = <String, List<Map<String, dynamic>>>{}.obs;
  final _categories = <String>[].obs;
  final _selectedCategory = 'all'.obs;
  final _isPlaying = false.obs;
  final _categoryLabels = <String, String>{}.obs;
  final progress = <int, Map<String, dynamic>>{}.obs;
  final savingIds = <int>{}.obs;
  final learningError = ''.obs;
  final libraryError = ''.obs;
  final editing = false.obs;
  final selectedScope = 'all'.obs;
  final topics = <Map<String, dynamic>>[].obs;

  // Các giá trị màn hình dùng để hiển thị và lọc từ.
  bool get isLoading => _isLoading.value;
  bool get isPlaying => _isPlaying.value;
  List<Map<String, dynamic>> get vocabularies => _vocabularies;
  Map<String, List<Map<String, dynamic>>> get groupedVocabularies =>
      _groupedVocabularies;
  List<String> get categories => _categories;
  String get selectedCategory => _selectedCategory.value;
  Map<String, String> get categoryLabels => _categoryLabels;

  static const int maxSessionWords = 10;

  // Lọc theo chủ đề và trạng thái học đồng thời.
  List<Map<String, dynamic>> get filteredVocabularies =>
      categoryWords.where(matchesScope).toList();

  int wordId(Map<String, dynamic> word) => int.parse('${word['vocab_id']}');
  bool isSaved(Map<String, dynamic> word) =>
      progress[wordId(word)]?['saved'] == true;
  bool needsReview(Map<String, dynamic> word) =>
      progress[wordId(word)]?['needs_review'] == true;
  bool isKnown(Map<String, dynamic> word) =>
      progress[wordId(word)]?['status'] == 'known' && !needsReview(word);
  bool isUnlearned(Map<String, dynamic> word) =>
      progress[wordId(word)]?['learned_at'] == null;
  bool matchesScope(Map<String, dynamic> word) => switch (selectedScope.value) {
    'saved' => isSaved(word),
    'review' => needsReview(word),
    'unlearned' => isUnlearned(word),
    'known' => isKnown(word),
    _ => true,
  };
  List<Map<String, dynamic>> wordsForCategory(String category) =>
      category == 'all'
      ? _vocabularies.toList()
      : (_groupedVocabularies[category] ?? const []);
  List<Map<String, dynamic>> get categoryWords =>
      wordsForCategory(_selectedCategory.value);
  int countForCategory(String category) =>
      wordsForCategory(category).where(matchesScope).length;
  int get learnedCount => categoryWords
      .where((w) => progress[wordId(w)]?['learned_at'] != null)
      .length;
  int get unlearnedCount => categoryWords.where(isUnlearned).length;
  int get knownCount => categoryWords.where(isKnown).length;
  int get reviewCount => categoryWords.where(needsReview).length;
  int get savedCount => categoryWords.where(isSaved).length;
  int? get selectedTopicId => selectedCategory.startsWith('topic_')
      ? int.tryParse(selectedCategory.substring(6))
      : null;

  bool get hasActiveFilters =>
      selectedScope.value != 'all' || _selectedCategory.value != 'all';

  void resetFilters() {
    selectedScope.value = 'all';
    _selectedCategory.value = 'all';
  }

  String get scopeDisplayName => switch (selectedScope.value) {
    'unlearned' => 'Chưa học',
    'review' => 'Cần ôn',
    'known' => 'Đã nhớ',
    'saved' => 'Đánh dấu',
    _ => 'Tất cả',
  };

  String _wordMeaning(Map<String, dynamic> word) =>
      '${word['meaning_vi'] ?? word['meaning_en'] ?? ''}'.trim();

  // Toàn bộ sổ từ cần ít nhất 2 nghĩa khác nhau để tạo đáp án nhiễu cho Quiz.
  bool get canBuildQuizDistractors {
    final distinctMeanings = <String>{};
    for (final word in _vocabularies) {
      final meaning = _wordMeaning(word);
      if (meaning.isNotEmpty) {
        distinctMeanings.add(meaning);
        if (distinctMeanings.length >= 2) return true;
      }
    }
    return false;
  }

  // Lọc đồng thời theo trạng thái, chủ đề và từ khóa tìm kiếm (nếu có).
  List<Map<String, dynamic>> searchFilteredVocabularies(String query) {
    final q = query.trim().toLowerCase();
    final base = filteredVocabularies;
    if (q.isEmpty) return base;
    return base
        .where(
          (w) =>
              '${w['word'] ?? ''} ${w['meaning_vi'] ?? ''} ${w['meaning_en'] ?? ''}'
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
  }

  // Số từ thực tế mở phiên Flashcard từ danh sách đã lọc (tối đa 10 từ/lượt).
  int flashcardSessionCount(List<Map<String, dynamic>> filtered) =>
      filtered.length > maxSessionWords ? maxSessionWords : filtered.length;

  // Số câu thực tế tạo phiên Quiz từ danh sách đã lọc (tối đa 10 câu/lượt).
  int quizSessionCount(List<Map<String, dynamic>> filtered) {
    if (!canBuildQuizDistractors) return 0;
    final eligible = filtered.where((w) => _wordMeaning(w).isNotEmpty).length;
    return eligible > maxSessionWords ? maxSessionWords : eligible;
  }

  // Chuyển bộ lọc hiện tại thành tùy chọn mở flashcard hoặc quiz.
  Map<String, dynamic> get studyOptions => {
    'scope': selectedScope.value,
    if (selectedTopicId != null) 'topic_id': selectedTopicId,
    if (selectedCategory == 'others') 'unassigned': true,
  };

  // Tùy chọn học bám sát danh sách từ sau lọc (kể cả khi có từ khóa tìm kiếm).
  Map<String, dynamic> studyOptionsFor(
    List<Map<String, dynamic>> filtered, {
    String query = '',
    bool forQuiz = false,
  }) {
    final count = forQuiz
        ? quizSessionCount(filtered)
        : flashcardSessionCount(filtered);
    final trimmedQuery = query.trim();
    final ids = filtered
        .where((w) => !forQuiz || _wordMeaning(w).isNotEmpty)
        .map(wordId)
        .take(50)
        .toList();
    return {
      ...studyOptions,
      if (count > 0) 'count': count,
      if (trimmedQuery.isNotEmpty && ids.isNotEmpty) 'vocab_ids': ids,
    };
  }

  String statusLabel(Map<String, dynamic> word) {
    final p = progress[wordId(word)];
    if (p?['needs_review'] == true) return 'Cần ôn';
    if (p?['status'] == 'known') return 'Đã nhớ';
    if (p?['learned_at'] != null) return 'Đang học';
    return 'Chưa học';
  }

  // Lấy trạng thái đã lưu, đã học và cần ôn của từng từ từ backend.
  Future<void> loadProgress() async {
    try {
      final rows = await _apiClient.get('/student/vocabulary/learning') as List;
      progress.assignAll({
        for (final raw in rows)
          int.parse('${raw['vocab_id']}'): Map<String, dynamic>.from(raw),
      });
      learningError.value = '';
    } catch (_) {
      learningError.value = 'Chưa tải được sổ từ và tiến độ. Vui lòng thử lại.';
    }
  }

  // Lưu hoặc bỏ lưu một từ; chờ server xác nhận rồi cập nhật giao diện.
  Future<void> toggleSaved(Map<String, dynamic> word) async {
    final id = wordId(word);
    if (savingIds.contains(id) || learningError.isNotEmpty) return;
    savingIds.add(id);
    try {
      final row = await _apiClient.put('/student/vocabulary/$id/saved', {
        'saved': !isSaved(word),
      });
      progress[id] = Map<String, dynamic>.from(row);
    } catch (_) {
      studyMessage('Chưa lưu được', 'Vui lòng kiểm tra kết nối rồi thử lại.');
    } finally {
      savingIds.remove(id);
    }
  }

  @override
  void onInit() {
    super.onInit();
    if (enableAudio) {
      _initializeAudio();
      _initializeTts();
    }
    loadVocabularies();
  }

  Future<void> _initializeAudio() async {
    try {
      // Cấu hình phiên phát audio trên thiết bị.
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      // Đặt âm lượng ban đầu.
      await _audioPlayer.setVolume(1.0);
    } catch (e) {
      /* Audio is optional; continue with the available fallback. */
    }
  }

  @override
  void onClose() {
    _playerInstance?.dispose();
    _ttsInstance?.stop();
    super.onClose();
  }

  void _initializeTts() async {
    try {
      await _flutterTts.setLanguage('en-US');
      await _flutterTts.setSpeechRate(0.6);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
    } catch (_) {
      // Nếu chưa khởi tạo được, thử lại khi người học bấm phát âm.
    }
  }

  // Tải sổ từ và chủ đề song song, sau đó ghép thêm tiến độ học.
  Future<void> loadVocabularies() async {
    _isLoading.value = true;
    libraryError.value = '';
    try {
      final data = await Future.wait([
        _apiClient.get('/student/vocabulary'),
        _apiClient.get('/student/vocabulary/categories/list'),
      ]);
      final response = data[0];
      final rows = response is Map
          ? response['data'] as List
          : response as List;
      _vocabularies.assignAll(
        rows.map((row) => Map<String, dynamic>.from(row)),
      );
      topics.assignAll(
        (data[1] as List).map((row) => Map<String, dynamic>.from(row)),
      );
      _categoryLabels.assignAll({
        'all': 'Tất cả chủ đề',
        'others': 'Chưa có chủ đề',
      });
      _groupedVocabularies.clear();
      final topicIds = {
        for (final topic in topics) int.parse('${topic['topic_id']}'),
      };
      for (final topic in topics) {
        _categoryLabels['topic_${topic['topic_id']}'] =
            '${topic['topic_name']}';
      }
      // Gom từ theo chủ đề; từ không có chủ đề hợp lệ vào nhóm chưa phân loại.
      for (final word in _vocabularies) {
        final topicId = int.tryParse('${word['topic_id']}');
        final key = topicIds.contains(topicId) ? 'topic_$topicId' : 'others';
        _groupedVocabularies.putIfAbsent(key, () => []).add(word);
      }
      _categories.assignAll([
        'all',
        ...topics.map((topic) => 'topic_${topic['topic_id']}'),
        'others',
      ]);
      if (!_categories.contains(selectedCategory)) {
        _selectedCategory.value = 'all';
      }
      await loadProgress();
    } catch (_) {
      libraryError.value =
          'Chưa tải được sổ từ. Vui lòng kiểm tra kết nối rồi thử lại.';
    } finally {
      _isLoading.value = false;
    }
  }

  // So sánh không phân biệt hoa thường để biết từ đã có trong sổ hay chưa.
  bool hasWordInNotebook(String wordText) {
    final normalized = wordText.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return _vocabularies.any(
      (item) => (item['word']?.toString().trim().toLowerCase() ?? '') == normalized,
    );
  }

  // Tra từ qua backend để chọn từ đưa vào sổ cá nhân.
  Future<List<Map<String, dynamic>>> searchDictionary([String query = '']) async {
    try {
      final response = await _apiClient.get(
        '/student/vocabulary/dictionary',
        queryParameters: query.trim().isEmpty ? null : {'q': query.trim()},
      );
      final rows = response is Map
          ? (response['data'] as List? ?? const [])
          : (response is List ? response : const []);
      return rows.map((row) => Map<String, dynamic>.from(row)).toList();
    } catch (_) {
      return const [];
    }
  }

  // Không có mã thì thêm từ mới, có mã thì cập nhật từ đang sửa.
  Future<String?> saveWord(Map<String, dynamic> data, {int? vocabId}) async {
    if (editing.value) return 'Đang lưu thay đổi, vui lòng chờ.';
    editing.value = true;
    try {
      if (vocabId == null) {
        await _apiClient.post('/student/vocabulary', data);
      } else {
        await _apiClient.put('/student/vocabulary/$vocabId', data);
      }
      await loadVocabularies();
      return null;
    } on ApiException catch (e) {
      return e.statusCode == 404
          ? 'Từ hoặc chủ đề không còn tồn tại. Hãy tải lại sổ từ.'
          : 'Chưa lưu được từ. Vui lòng kiểm tra kết nối rồi thử lại.';
    } catch (_) {
      return 'Chưa lưu được từ. Vui lòng thử lại.';
    } finally {
      editing.value = false;
    }
  }

  // Xóa từ trong sổ rồi tải lại danh sách.
  Future<String?> deleteWord(Map<String, dynamic> word) async {
    if (editing.value) return 'Đang lưu thay đổi, vui lòng chờ.';
    editing.value = true;
    try {
      await _apiClient.delete('/student/vocabulary/${wordId(word)}');
      await loadVocabularies();
      return null;
    } catch (_) {
      return 'Chưa xóa được từ. Vui lòng tải lại rồi thử lại.';
    } finally {
      editing.value = false;
    }
  }

  // Thêm hoặc đổi tên chủ đề của người học.
  Future<String?> saveTopic(String name, {int? topicId}) async {
    if (editing.value) return 'Đang lưu thay đổi, vui lòng chờ.';
    editing.value = true;
    try {
      if (topicId == null) {
        await _apiClient.post('/student/vocabulary/topics', {
          'name': name.trim(),
        });
      } else {
        await _apiClient.put('/student/vocabulary/topics/$topicId', {
          'name': name.trim(),
        });
      }
      await loadVocabularies();
      return null;
    } on ApiException catch (e) {
      return e.statusCode == 409
          ? 'Bạn đã có chủ đề với tên này.'
          : 'Chưa lưu được chủ đề. Vui lòng thử lại.';
    } catch (_) {
      return 'Chưa lưu được chủ đề. Vui lòng thử lại.';
    } finally {
      editing.value = false;
    }
  }

  // Gửi yêu cầu xóa chủ đề và tải lại sổ từ.
  Future<String?> deleteTopic(int topicId) async {
    if (editing.value) return 'Đang lưu thay đổi, vui lòng chờ.';
    editing.value = true;
    try {
      await _apiClient.delete('/student/vocabulary/topics/$topicId');
      await loadVocabularies();
      return null;
    } catch (_) {
      return 'Chưa xóa được chủ đề. Vui lòng thử lại.';
    } finally {
      editing.value = false;
    }
  }

  void selectCategory(String category) {
    _selectedCategory.value = category;
  }

  String getCategoryDisplayName(String category) {
    if (category == 'all') return 'Tất cả chủ đề';
    if (category == 'others') return 'Chưa có chủ đề';
    final label = _categoryLabels[category];
    if (label != null && label.isNotEmpty) return label;
    switch (category) {
      case 'business':
        return 'Kinh doanh (Business)';
      case 'travel':
        return 'Du lịch (Travel)';
      case 'technology':
        return 'Công nghệ (Technology)';
      case 'daily_life':
        return 'Đời sống (Daily Life)';
      case 'finance':
        return 'Tài chính (Finance)';
      case 'health':
        return 'Sức khỏe (Health)';
      default:
        return category.replaceAll('_', ' ').toUpperCase();
    }
  }

  Future<void> refreshVocabularies() async {
    await loadVocabularies();
  }

  // Ưu tiên audio từ điển -> Google TTS MP3 (hỗ trợ cả cụm từ) -> TTS thiết bị (offline).
  Future<void> playPronunciation(String word) async {
    word = word.trim();
    if (word.isEmpty) return;
    if (_isPlaying.value) {
      return;
    }

    try {
      _isPlaying.value = true;

      // 1. Thử audio phát âm từ từ điển bên ngoài (chỉ phù hợp từ đơn).
      if (!word.contains(' ')) {
        final audioUrl = await _getAudioFromDictionaryAPI(word.toLowerCase());
        if (audioUrl != null) {
          try {
            await _playAudioFromUrl(audioUrl);
            return;
          } catch (_) {
            await _audioPlayer.stop();
          }
        }
      }

      // 2. Dự phòng phát âm MP3 trực tuyến (hỗ trợ cả từ đơn lẫn cụm từ trên máy ảo).
      final ttsMp3Url =
          'https://translate.google.com/translate_tts?ie=UTF-8&client=tw-ob&tl=en&q=${Uri.encodeQueryComponent(word)}';
      try {
        await _playAudioFromUrl(ttsMp3Url);
        return;
      } catch (_) {
        await _audioPlayer.stop();
      }

      // 3. Dự phòng ngoại tuyến bằng giọng đọc TTS của thiết bị.
      await _playWithTTS(word);
    } catch (e) {
      studyMessage(
        'Lỗi phát âm',
        'Không thể phát âm từ "$word": ${e.toString()}',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 3),
        backgroundColor: Colors.orange[100],
        colorText: Colors.orange[800],
      );
    } finally {
      _isPlaying.value = false;
    }
  }

  // Lấy URL audio đầu tiên trong phần phiên âm của từ điển bên ngoài.
  Future<String?> _getAudioFromDictionaryAPI(String word) async {
    try {
      final dio = Dio();
      dio.options.connectTimeout = const Duration(seconds: 5);
      dio.options.receiveTimeout = const Duration(seconds: 8);

      final response = await dio.get(
        'https://api.dictionaryapi.dev/api/v2/entries/en/${Uri.encodeComponent(word)}',
      );

      if (response.statusCode == 200 && response.data is List) {
        final List data = response.data;
        for (final entry in data) {
          if (entry['phonetics'] != null) {
            for (final phonetic in entry['phonetics']) {
              final raw = phonetic['audio']?.toString().trim() ?? '';
              if (raw.isNotEmpty) {
                return raw.startsWith('//') ? 'https:$raw' : raw;
              }
            }
          }
        }
      }
    } catch (_) {
      /* Audio is optional; continue with the available fallback. */
    }
    return null;
  }

  Future<void> _playAudioFromUrl(String audioUrl) async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer
          .setUrl(audioUrl, headers: const {'User-Agent': 'Mozilla/5.0'})
          .timeout(const Duration(seconds: 10));
      await _audioPlayer.setVolume(1.0);
      await _audioPlayer.play().timeout(const Duration(seconds: 10));
    } catch (e) {
      throw Exception('Audio playback failed: $e');
    }
  }

  Future<void> _playWithTTS(String word) async {
    try {
      await _flutterTts.awaitSpeakCompletion(true);
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);

      await _flutterTts.speak(word);
    } catch (e) {
      throw Exception('TTS failed: $e');
    }
  }
}
