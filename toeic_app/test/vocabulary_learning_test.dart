import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:toeic_app/controllers/vocabulary_controller.dart';
import 'package:toeic_app/controllers/vocabulary_study_controller.dart';
import 'package:toeic_app/controllers/vocab_quiz_controller.dart';
import 'package:toeic_app/core/api_client.dart';
import 'package:toeic_app/screens/vocabulary_screen.dart';
import 'package:toeic_app/screens/vocab_quiz_results_screen.dart';
import 'package:toeic_app/screens/vocab_quiz_screen.dart';
import 'package:toeic_app/screens/vocabulary_word_editor_screen.dart';
import 'package:toeic_app/ui/toeic_theme.dart';

class LearningApi implements ApiClient {
  final words = <Map<String, dynamic>>[
    {'vocab_id': 1, 'word': 'office', 'meaning_vi': 'văn phòng', 'topic_id': 1},
    {
      'vocab_id': 2,
      'word': 'contract',
      'meaning_vi': 'hợp đồng',
      'topic_id': 1,
    },
    {
      'vocab_id': 3,
      'word': 'flight',
      'meaning_vi': 'chuyến bay',
      'topic_id': 2,
    },
  ];
  final topicRows = <Map<String, dynamic>>[
    {'topic_id': 1, 'topic_name': 'Office'},
    {'topic_id': 2, 'topic_name': 'Travel'},
  ];
  int nextWordId = 4;
  int nextTopicId = 3;
  final progress = <int, Map<String, dynamic>>{};
  int studyIndex = 0;
  int knownCount = 0;
  int finishes = 0;
  bool offline = false;
  Map<String, dynamic>? quizOptions;
  Map<String, dynamic>? submitted;

  Map<String, dynamic> study() => {
    'session_id': 8,
    'words': words.take(2).toList(),
    'current_index': studyIndex,
    'known_count': knownCount,
    'completed': studyIndex == 2,
  };

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (offline) throw const ApiException('Offline');
    if (path.endsWith('/learning')) return progress.values.toList();
    if (path.endsWith('/categories/list')) {
      return topicRows
          .map(
            (topic) => {
              ...topic,
              'word_count': words
                  .where((w) => w['topic_id'] == topic['topic_id'])
                  .length,
            },
          )
          .toList();
    }
    if (path.endsWith('/dictionary')) {
      return {
        'success': true,
        'data': [
          {
            'vocab_id': 101,
            'word': 'negotiate',
            'meaning_vi': 'đàm phán, thương lượng',
            'pronunciation': '/nɪˈɡoʊʃieɪt/',
            'part_of_speech': 'verb',
            'topic_name': 'Business',
            'example_sentence': 'We need to negotiate better terms.',
          },
        ],
      };
    }
    return {'success': true, 'data': words};
  }

  @override
  Future<dynamic> put(String path, Map<String, dynamic> data) async {
    if (offline) throw const ApiException('Offline');
    if (path.endsWith('/card')) {
      studyIndex++;
      if (data['known'] == true) knownCount++;
      return study();
    }
    if (path.contains('/topics/')) {
      final id = int.parse(path.split('/').last);
      final index = topicRows.indexWhere((topic) => topic['topic_id'] == id);
      return topicRows[index] = {'topic_id': id, 'topic_name': data['name']};
    }
    if (path.endsWith('/saved')) {
      final id = int.parse(path.split('/')[3]);
      return progress[id] = {
        ...?progress[id],
        'vocab_id': id,
        'saved': data['saved'],
      };
    }
    final id = int.parse(path.split('/').last);
    final index = words.indexWhere((word) => word['vocab_id'] == id);
    return words[index] = {...data, 'vocab_id': id};
  }

  @override
  Future<dynamic> delete(String path) async {
    if (offline) throw const ApiException('Offline');
    final id = int.parse(path.split('/').last);
    if (path.contains('/topics/')) {
      topicRows.removeWhere((topic) => topic['topic_id'] == id);
      for (final word in words.where((word) => word['topic_id'] == id)) {
        word['topic_id'] = null;
      }
    } else {
      words.removeWhere((word) => word['vocab_id'] == id);
      progress.remove(id);
    }
    return {'deleted': true};
  }

  @override
  Future<dynamic> post(String path, Map<String, dynamic> data) async {
    if (path.endsWith('/finish')) {
      finishes++;
      submitted = data;
      if (offline) throw const ApiException('Offline');
      progress[1] = {
        ...?progress[1],
        'vocab_id': 1,
        'learned_at': '2026-11-03',
        'status': 'learning',
        'needs_review': true,
      };
      return {
        'correct': 0,
        'total': 1,
        'duration_minutes': 1,
        'details': [
          {
            'vocab_id': 1,
            'word': 'office',
            'correct_label': 'B',
            'selected_label': (data['answers'] as List).first['selected_label'],
            'is_correct': false,
            'choices': [
              {'label': 'A', 'text': 'hợp đồng'},
              {'label': 'B', 'text': 'văn phòng'},
            ],
          },
        ],
      };
    }
    if (offline) throw const ApiException('Offline');
    if (path == '/student/vocabulary') {
      final word = {...data, 'vocab_id': nextWordId++};
      words.add(word);
      return word;
    }
    if (path.endsWith('/topics')) {
      final topic = {'topic_id': nextTopicId++, 'topic_name': data['name']};
      topicRows.add(topic);
      return topic;
    }
    if (path.endsWith('/study/sessions')) return study();
    quizOptions = data;
    return {
      'session_id': 9,
      'questions': [
        {
          'vocab_id': 1,
          'word': 'office',
          'prompt': 'Nghĩa của office?',
          'choices': [
            {'label': 'A', 'text': 'hợp đồng'},
            {'label': 'B', 'text': 'văn phòng'},
          ],
        },
      ],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Get.reset());

  test(
    'Saved words and topic progress stay separate from remembered words',
    () async {
      final api = LearningApi();
      api.progress[1] = {
        'vocab_id': 1,
        'saved': true,
        'learned_at': '2026-11-03',
        'status': 'known',
      };
      api.progress[2] = {
        'vocab_id': 2,
        'saved': false,
        'learned_at': '2026-11-03',
        'status': 'learning',
        'needs_review': true,
      };
      final c = VocabularyController(apiClient: api, enableAudio: false);
      addTearDown(c.onClose);
      await c.loadVocabularies();
      c.selectCategory('topic_1');
      expect(c.learnedCount, 2);
      expect(c.knownCount, 1);
      expect(c.reviewCount, 1);
      c.selectedScope.value = 'saved';
      expect(c.filteredVocabularies.map(c.wordId), [1]);
      await c.toggleSaved(api.words[0]);
      expect(c.filteredVocabularies, isEmpty);
      expect(c.knownCount, 1);
      c.selectedScope.value = 'review';
      expect(c.filteredVocabularies.map(c.wordId), [2]);
      expect(c.studyOptions, {'scope': 'review', 'topic_id': 1});
      c.selectCategory('topic_2');
      expect(c.learnedCount, 0);
      expect(c.filteredVocabularies, isEmpty);
    },
  );

  test(
    'A failed progress refresh is visible and blocks stale bookmark changes',
    () async {
      final api = LearningApi();
      final c = VocabularyController(apiClient: api, enableAudio: false);
      addTearDown(c.onClose);
      await c.loadVocabularies();
      api.offline = true;
      await c.loadProgress();
      expect(c.learningError.isNotEmpty, true);
      await c.toggleSaved(api.words[0]);
      expect(api.progress, isEmpty);
      api.offline = false;
      await c.loadProgress();
      expect(c.learningError.value, '');
      await c.toggleSaved(api.words[0]);
      expect(c.isSaved(api.words[0]), true);
    },
  );

  test(
    'Flashcards resume persisted position and keep current card after a failed save',
    () async {
      final api = LearningApi();
      final c = VocabularyStudyController(
        apiClient: api,
        options: {'scope': 'saved'},
      );
      await c.start();
      await c.rate(true); // Cannot rate before revealing the meaning.
      expect(c.index.value, 0);
      c.revealed.value = true;
      api.offline = true;
      await c.rate(true);
      expect(c.index.value, 0);
      expect(c.revealed.value, true);
      expect(c.error.isNotEmpty, true);
      api.offline = false;
      await c.rate(true);
      expect(c.index.value, 1);
      expect(c.revealed.value, false);
      final resumed = VocabularyStudyController(
        apiClient: api,
        options: {'scope': 'saved'},
      );
      await resumed.start();
      expect(resumed.currentWord!['vocab_id'], 2);
      resumed.revealed.value = true;
      await resumed.rate(false);
      expect(resumed.completed.value, true);
      expect(resumed.knownCount.value, 1);
    },
  );

  test(
    'Quiz submits to the server, keeps answers on failure and reuses a saved result',
    () async {
      final api = LearningApi();
      final c = VocabQuizController(apiClient: api);
      await c.startQuizWithOptions({'scope': 'saved', 'topic_id': 1});
      expect(api.quizOptions!['scope'], 'saved');
      expect(api.quizOptions!['topic_id'], 1);
      expect(c.currentQuestion!.containsKey('correct_label'), false);
      c.selectAnswer('A');
      api.offline = true;
      expect(await c.finishAndSubmit(), isNull);
      expect(c.selectedLabelForCurrent, 'A');
      expect(c.error.isNotEmpty, true);
      api.offline = false;
      expect(await c.finishAndSubmit(), {'correct': 0, 'total': 1});
      expect(api.submitted!['answers'], [
        {'vocab_id': 1, 'selected_label': 'A'},
      ]);
      expect(c.buildAnswerDetails().single['is_correct'], false);
      final finishes = api.finishes;
      await c.finishAndSubmit();
      expect(api.finishes, finishes);
    },
  );

  testWidgets('Library works on a small phone and can save/filter a word', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = LearningApi();
    Get.put(VocabularyController(apiClient: api, enableAudio: false));
    await tester.pumpWidget(
      GetMaterialApp(theme: toeicTheme(), home: const VocabularyScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trạng thái học'), findsOneWidget);
    expect(find.text('Chủ đề'), findsWidgets);
    expect(find.text('3 từ'), findsOneWidget);
    expect(find.text('Flashcard (3)'), findsOneWidget);
    expect(find.text('Làm Quiz (3)'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Đánh dấu từ').first);
    await tester.tap(find.byTooltip('Đánh dấu từ').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đánh dấu'));
    await tester.tap(find.text('Đánh dấu'));
    await tester.pumpAndSettle();
    expect(find.text('1 từ'), findsOneWidget);
    expect(find.text('Flashcard (1)'), findsOneWidget);
    expect(find.text('Làm Quiz (1)'), findsOneWidget);
    expect(find.text('office'), findsOneWidget);
    expect(find.text('contract'), findsNothing);
    expect(find.text('Xóa bộ lọc'), findsOneWidget);
    await tester.tap(find.text('Xóa bộ lọc'));
    await tester.pumpAndSettle();
    expect(find.text('3 từ'), findsOneWidget);
    expect(find.text('contract'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Two-level status and topic filters stay synchronized and support known/unassigned',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = LearningApi();
      api.words.add({
        'vocab_id': 4,
        'word': 'agenda',
        'meaning_vi': 'chương trình nghị sự',
        'topic_id': null,
      });
      api.progress[1] = {
        'vocab_id': 1,
        'learned_at': '2026-11-03',
        'status': 'known',
        'needs_review': false,
      };
      api.progress[2] = {
        'vocab_id': 2,
        'learned_at': '2026-11-03',
        'status': 'learning',
        'needs_review': true,
      };
      Get.put(VocabularyController(apiClient: api, enableAudio: false));
      await tester.pumpWidget(
        GetMaterialApp(theme: toeicTheme(), home: const VocabularyScreen()),
      );
      await tester.pumpAndSettle();

      // Verify both filter sections and all 5 status chips + unassigned topic exist
      expect(find.text('Tất cả'), findsOneWidget);
      expect(find.text('Chưa học'), findsWidgets);
      expect(find.text('Cần ôn'), findsWidgets);
      expect(find.text('Đã nhớ'), findsWidgets);
      expect(find.text('Đánh dấu'), findsOneWidget);
      expect(find.text('Tất cả chủ đề (4)'), findsOneWidget);
      expect(find.text('Office (2)'), findsOneWidget);
      expect(find.text('Travel (1)'), findsOneWidget);
      expect(find.text('Chưa có chủ đề (1)'), findsOneWidget);
      expect(find.text('4 từ'), findsOneWidget);

      // Filter by status "Đã nhớ" AND topic "Office"
      await tester.ensureVisible(find.text('Đã nhớ').first);
      await tester.tap(find.text('Đã nhớ').first);
      await tester.pumpAndSettle();
      expect(find.text('1 từ'), findsOneWidget);
      expect(find.text('Office (1)'), findsOneWidget);
      expect(find.text('Travel (0)'), findsOneWidget);

      await tester.ensureVisible(find.text('Travel (0)'));
      await tester.tap(find.text('Travel (0)'));
      await tester.pumpAndSettle();
      expect(find.text('0 từ'), findsOneWidget);
      expect(find.text('Flashcard (0)'), findsOneWidget);
      expect(find.text('Làm Quiz (0)'), findsOneWidget);
      expect(find.text('Quay về Tất cả'), findsOneWidget);

      // Reset via empty-state "Quay về Tất cả"
      await tester.ensureVisible(find.text('Quay về Tất cả'));
      await tester.tap(find.text('Quay về Tất cả'));
      await tester.pumpAndSettle();
      expect(find.text('4 từ'), findsOneWidget);

      // Filter by "Chưa có chủ đề"
      await tester.ensureVisible(find.text('Chưa có chủ đề (1)'));
      await tester.tap(find.text('Chưa có chủ đề (1)'));
      await tester.pumpAndSettle();
      expect(find.text('1 từ'), findsOneWidget);
      expect(find.text('agenda'), findsOneWidget);
      expect(find.text('office'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Quiz result offers review and retry for wrong or blank words', (
    tester,
  ) async {
    final c = VocabQuizController(apiClient: LearningApi());
    await c.startQuizWithTopic(null);
    await c.finishAndSubmit();
    await tester.pumpWidget(
      GetMaterialApp(
        theme: toeicTheme(),
        home: VocabQuizResultsScreen(controller: c),
      ),
    );
    expect(find.text('Ôn từ sai và bỏ trống'), findsOneWidget);
    expect(find.text('Quiz lại các từ này'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'A learner can add, retry a failed save, edit and delete their own word',
    (tester) async {
      final api = LearningApi()..words.clear();
      final c = Get.put(
        VocabularyController(apiClient: api, enableAudio: false),
      );
      await tester.pumpWidget(
        GetMaterialApp(theme: toeicTheme(), home: const VocabularyScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo từ mới'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập Từ tiếng Anh.'), findsOneWidget);
      expect(find.text('Vui lòng nhập Nghĩa tiếng Việt.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'invoice');
      await tester.enterText(find.byType(TextFormField).at(1), 'hóa đơn');
      FocusManager.instance.primaryFocus?.unfocus();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      api.offline = true;
      await tester.ensureVisible(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      expect(
        find.text('Chưa lưu được từ. Vui lòng kiểm tra kết nối rồi thử lại.'),
        findsOneWidget,
      );
      expect(api.words, isEmpty);
      expect(find.text('invoice'), findsOneWidget);
      api.offline = false;
      await tester.ensureVisible(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      expect(c.vocabularies.single['word'], 'invoice');
      await tester.ensureVisible(find.byTooltip('Tùy chọn từ'));
      await tester.tap(find.byTooltip('Tùy chọn từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa từ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'receipt');
      FocusManager.instance.primaryFocus?.unfocus();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      expect(c.vocabularies.single['word'], 'receipt');
      await tester.ensureVisible(find.byTooltip('Tùy chọn từ'));
      await tester.tap(find.byTooltip('Tùy chọn từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa từ'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa “receipt”?'), findsOneWidget);
      await tester.tap(find.text('Xóa từ'));
      await tester.pumpAndSettle();
      expect(c.vocabularies, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Topic creation inside the word form keeps input and assigns the new topic',
    (tester) async {
      final api = LearningApi()
        ..words.clear()
        ..topicRows.clear();
      final c = VocabularyController(apiClient: api, enableAudio: false);
      addTearDown(c.onClose);
      await c.loadVocabularies();
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    Get.to(() => VocabularyWordEditorScreen(controller: c)),
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo từ mới'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'meeting');
      await tester.enterText(find.byType(TextFormField).at(1), 'cuộc họp');
      FocusManager.instance.primaryFocus?.unfocus();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tạo chủ đề mới'));
      await tester.tap(find.text('Tạo chủ đề mới'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, 'Work');
      await tester.tap(find.text('Lưu chủ đề'));
      await tester.pumpAndSettle();
      expect(find.text('meeting'), findsOneWidget);
      await tester.ensureVisible(find.byType(DropdownButtonFormField<int>));
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Work').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu từ'));
      await tester.pumpAndSettle();
      expect(api.words.single['topic_id'], api.topicRows.single['topic_id']);
      expect(api.words.single['word'], 'meeting');
      final topicId = api.topicRows.single['topic_id'] as int;
      c.selectCategory('topic_$topicId');
      await c.deleteTopic(topicId);
      expect(c.selectedCategory, 'all');
      expect(c.vocabularies.single['topic_id'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Library quiz arguments and result return preserve working navigation',
    (tester) async {
      final api = LearningApi();
      await tester.pumpWidget(
        GetMaterialApp(
          theme: toeicTheme(),
          initialRoute: '/vocabulary',
          getPages: [
            GetPage(
              name: '/vocabulary',
              page: () => const VocabularyScreen(),
              binding: BindingsBuilder(
                () => Get.lazyPut(
                  () =>
                      VocabularyController(apiClient: api, enableAudio: false),
                ),
              ),
            ),
            GetPage(
              name: '/vocab-quiz',
              page: () => const VocabQuizScreen(),
              binding: BindingsBuilder(
                () => Get.lazyPut(() => VocabQuizController(apiClient: api)),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Office (2)'));
      await tester.tap(find.text('Office (2)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Làm Quiz (2)'));
      await tester.tap(find.text('Làm Quiz (2)'));
      await tester.pumpAndSettle();
      expect(api.quizOptions!['topic_id'], 1);
      expect(api.quizOptions!['count'], 2);
      await tester.ensureVisible(find.text('Xem kết quả'));
      await tester.tap(find.text('Xem kết quả'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Về thư viện'));
      await tester.tap(find.text('Về thư viện'));
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/vocabulary');
      expect(find.text('Flashcard (3)'), findsOneWidget);
      expect(Get.find<VocabularyController>().reviewCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Learner can search system TOEIC dictionary and add a word to their notebook',
    (tester) async {
      final api = LearningApi()..words.clear();
      final c = Get.put(
        VocabularyController(apiClient: api, enableAudio: false),
      );
      await c.loadVocabularies();
      await tester.pumpWidget(
        GetMaterialApp(
          theme: toeicTheme(),
          home: VocabularyWordEditorScreen(controller: c),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tìm trong cơ sở dữ liệu'), findsOneWidget);
      expect(find.text('Tạo từ mới'), findsOneWidget);
      await tester.tap(find.text('Tìm trong cơ sở dữ liệu'));
      await tester.pumpAndSettle();
      expect(find.text('negotiate'), findsOneWidget);
      expect(find.text('đàm phán, thương lượng'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Thêm'));
      await tester.pumpAndSettle();
      expect(c.vocabularies.single['word'], 'negotiate');
      expect(find.text('Đã có trong sổ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
