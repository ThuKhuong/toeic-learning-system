// Giao diện sổ từ: tách rõ bộ lọc trạng thái học & chủ đề, nổi bật số từ phù hợp và học đồng bộ.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/vocabulary_controller.dart';
import '../ui/toeic_theme.dart';
import '../ui/toeic_widgets.dart';
import 'vocabulary_study_screen.dart';
import 'vocabulary_word_editor_screen.dart';
import 'vocabulary_topic_screen.dart';

class VocabularyScreen extends StatefulWidget {
  const VocabularyScreen({super.key});
  @override
  State<VocabularyScreen> createState() => _VocabularyScreenState();
}

class _VocabularyScreenState extends State<VocabularyScreen> {
  final c = Get.find<VocabularyController>();
  final _searchCtrl = TextEditingController();
  String query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // Dùng chung màn hình nhập liệu cho thêm mới và sửa từ có sẵn.
  void editWord([Map<String, dynamic>? word]) =>
      Get.to(() => VocabularyWordEditorScreen(controller: c, word: word));

  // Đặt lại toàn bộ bộ lọc trạng thái, chủ đề và ô tìm kiếm về mặc định.
  void _clearAllFilters() {
    c.resetFilters();
    if (_searchCtrl.text.isNotEmpty || query.isNotEmpty) {
      _searchCtrl.clear();
      setState(() => query = '');
    }
  }

  // Hỏi xác nhận rồi chuyển yêu cầu xóa sang controller.
  Future<void> deleteWord(Map<String, dynamic> word) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Xóa “${word['word']}”?'),
        content: const Text(
          'Từ và tiến độ học của từ này sẽ được xóa khỏi sổ cá nhân.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Xóa từ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final message = await c.deleteWord(word);
    if (mounted && message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => StudyScaffold(
    appBar: AppBar(title: const Text('Sổ từ của tôi')),
    bottomNavigationBar: const StudyNavigation(selected: 2),
    body: Obx(() {
      final totalInCategory = c.categoryWords.length;
      final filteredWords = words;
      final matched = filteredWords.length;
      final flashcardCount = c.flashcardSessionCount(filteredWords);
      final quizCount = c.quizSessionCount(filteredWords);
      final hasFilter = c.hasActiveFilters || query.isNotEmpty;
      final baseStudyBlocked = c.isLoading || c.learningError.isNotEmpty;
      final flashcardDisabled = baseStudyBlocked || flashcardCount == 0;
      final quizDisabled = baseStudyBlocked || quizCount == 0;

      return RefreshIndicator(
        onRefresh: c.refreshVocabularies,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: StudyPage(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Hàng thao tác quản lý sổ từ (giữ nguyên nghiệp vụ thêm từ & chủ đề)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: ToeicColors.teal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: c.editing.value ? null : () => editWord(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(
                          'Thêm từ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: ToeicColors.ink,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () =>
                            Get.to(() => VocabularyTopicScreen(controller: c)),
                        icon: const Icon(
                          Icons.folder_outlined,
                          size: 17,
                          color: ToeicColors.teal,
                        ),
                        label: const Text(
                          'Chủ đề',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),

                if (c.libraryError.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _errorBanner(c.libraryError.value, c.refreshVocabularies),
                ],
                if (c.learningError.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _errorBanner(c.learningError.value, c.loadProgress),
                ],

                // 2. Thanh tìm kiếm gọn nhẹ
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Tìm từ tiếng Anh hoặc nghĩa tiếng Việt',
                    hintStyle: const TextStyle(
                      fontSize: 13.5,
                      color: ToeicColors.muted,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: ToeicColors.muted,
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa từ khóa',
                            icon: const Icon(Icons.close_rounded, size: 17),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => query = '');
                            },
                          ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: ToeicColors.teal,
                        width: 1.3,
                      ),
                    ),
                  ),
                ),

                // 3. Khu vực bộ lọc tách biệt 2 tầng rõ ràng: Trạng thái học & Chủ đề
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tầng 1: Trạng thái học
                      Row(
                        children: [
                          const Icon(
                            Icons.tune_rounded,
                            size: 15,
                            color: ToeicColors.teal,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Trạng thái học',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: ToeicColors.ink,
                              ),
                            ),
                          ),
                          if (hasFilter) ...[
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: _clearAllFilters,
                              borderRadius: BorderRadius.circular(6),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.restart_alt_rounded,
                                      size: 14,
                                      color: ToeicColors.teal,
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      'Xóa bộ lọc',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: ToeicColors.teal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final item in [
                              ('all', 'Tất cả', totalInCategory),
                              ('unlearned', 'Chưa học', c.unlearnedCount),
                              ('review', 'Cần ôn', c.reviewCount),
                              ('known', 'Đã nhớ', c.knownCount),
                              ('saved', 'Đánh dấu', c.savedCount),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: _statusChip(
                                  label: item.$2,
                                  count: item.$3,
                                  selected: c.selectedScope.value == item.$1,
                                  enabled: c.learningError.isEmpty,
                                  onTap: () => c.selectedScope.value = item.$1,
                                ),
                              ),
                          ],
                        ),
                      ),

                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                      ),

                      // Tầng 2: Chủ đề
                      const Row(
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            size: 15,
                            color: ToeicColors.teal,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Chủ đề',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: ToeicColors.ink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final category in c.categories)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: _topicChip(
                                  label: c.getCategoryDisplayName(category),
                                  count: c.countForCategory(category),
                                  selected: c.selectedCategory == category,
                                  onTap: () => c.selectCategory(category),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 4. Tổng số từ phù hợp nổi bật & 2 nút học đồng bộ theo danh sách lọc
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD5EDE8)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF7F4),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$matched từ',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: ToeicColors.teal,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Phù hợp bộ lọc hiện tại',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: ToeicColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${c.scopeDisplayName} · ${c.getCategoryDisplayName(c.selectedCategory)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: ToeicColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _studyButton(
                              icon: Icons.style_outlined,
                              label: 'Flashcard ($flashcardCount)',
                              primary: true,
                              onPressed: flashcardDisabled
                                  ? null
                                  : () async {
                                      await Get.to(
                                        () => VocabularyStudyScreen(
                                          options: c.studyOptionsFor(
                                            filteredWords,
                                            query: query,
                                            forQuiz: false,
                                          ),
                                        ),
                                      );
                                      await c.loadProgress();
                                    },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _studyButton(
                              icon: Icons.quiz_outlined,
                              label: 'Làm Quiz ($quizCount)',
                              primary: false,
                              onPressed: quizDisabled
                                  ? null
                                  : () async {
                                      await Get.toNamed(
                                        '/vocab-quiz',
                                        arguments: c.studyOptionsFor(
                                          filteredWords,
                                          query: query,
                                          forQuiz: true,
                                        ),
                                      );
                                      await c.loadProgress();
                                    },
                            ),
                          ),
                        ],
                      ),
                      if (matched > VocabularyController.maxSessionWords)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Mỗi lượt học lấy tối đa ${VocabularyController.maxSessionWords} từ trong $matched từ đã lọc.',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: ToeicColors.muted,
                            ),
                          ),
                        )
                      else if (matched > 0 &&
                          quizCount == 0 &&
                          !c.canBuildQuizDistractors)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text(
                            'Cần ít nhất 2 từ khác nghĩa trong sổ để mở Làm Quiz.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: ToeicColors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // 5. Danh sách thẻ từ vựng tối giản
                const SizedBox(height: 12),
                if (c.isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (filteredWords.isEmpty)
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 168),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StudyEmpty(
                            title: 'Không có từ phù hợp',
                            message: _emptyMessage(),
                            icon: Icons.menu_book_outlined,
                            onRetry: c.libraryError.isNotEmpty
                                ? c.refreshVocabularies
                                : null,
                          ),
                          if (hasFilter) ...[
                            const SizedBox(height: 4),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: ToeicColors.teal,
                                side: const BorderSide(
                                  color: Color(0xFFBFE7DE),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: _clearAllFilters,
                              icon: const Icon(
                                Icons.restart_alt_rounded,
                                size: 17,
                              ),
                              label: const Text('Quay về Tất cả'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  ...filteredWords.map(_wordCard),
              ],
            ),
          ),
        ),
      );
    }),
  );

  String _emptyMessage() {
    if (query.isNotEmpty) {
      return 'Không có từ nào khớp từ khóa “${_searchCtrl.text.trim()}” trong bộ lọc hiện tại.';
    }
    return switch (c.selectedScope.value) {
      'saved' =>
        'Chưa có từ được đánh dấu trong ${c.getCategoryDisplayName(c.selectedCategory).toLowerCase()}.',
      'review' =>
        'Chưa có từ cần ôn trong ${c.getCategoryDisplayName(c.selectedCategory).toLowerCase()}.',
      'known' =>
        'Chưa có từ đã nhớ trong ${c.getCategoryDisplayName(c.selectedCategory).toLowerCase()}.',
      'unlearned' =>
        'Bạn đã học hết các từ trong ${c.getCategoryDisplayName(c.selectedCategory).toLowerCase()}.',
      _ =>
        c.selectedCategory != 'all'
            ? 'Chưa có từ vựng nào trong nhóm này.'
            : 'Bấm “Thêm từ” để nhập từ tiếng Anh và nghĩa bạn muốn học.',
    };
  }

  // Khung báo lỗi gọn nhẹ kèm nút thử lại.
  Widget _errorBanner(String text, VoidCallback onRetry) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFFECACA)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, color: ToeicColors.ink),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Thử lại')),
      ],
    ),
  );

  // Chip trạng thái học (dạng pill đậm xanh ngọc khi chọn).
  Widget _statusChip({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    final bg = selected ? ToeicColors.teal : const Color(0xFFF8FAFC);
    final fg = selected
        ? Colors.white
        : (enabled ? ToeicColors.ink : ToeicColors.muted);
    final badgeBg = selected
        ? Colors.white.withValues(alpha: 0.22)
        : const Color(0xFFE2E8F0);
    final badgeFg = selected ? Colors.white : const Color(0xFF475569);
    final border = selected ? ToeicColors.teal : const Color(0xFFE2E8F0);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Chip chủ đề (bo góc nhẹ, nền xanh ngọc nhạt khi chọn để phân cấp rõ với Trạng thái).
  Widget _topicChip({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final bg = selected ? const Color(0xFFEAF7F4) : Colors.white;
    final fg = selected ? ToeicColors.teal : ToeicColors.ink;
    final border = selected ? ToeicColors.teal : const Color(0xFFE2E8F0);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border, width: selected ? 1.2 : 1),
          ),
          child: Text(
            '$label ($count)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }

  // Nút mở lượt học Flashcard / Làm Quiz đồng bộ với số từ thực tế sau lọc.
  Widget _studyButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    required bool primary,
  }) {
    final bg = primary ? ToeicColors.teal : const Color(0xFFEAF7F4);
    final fg = primary ? Colors.white : ToeicColors.teal;
    final border = onPressed == null
        ? const Color(0xFFE2E8F0)
        : (primary ? ToeicColors.teal : const Color(0xFFBFE7DE));

    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: const Color(0xFFF1F5F9),
        disabledForegroundColor: const Color(0xFF94A3B8),
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: border),
        ),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Thẻ từ vựng tối giản: từ, phiên âm, nút thao tác, nghĩa, nhãn và ví dụ.
  Widget _wordCard(Map<String, dynamic> w) {
    final saved = c.isSaved(w);
    final status = c.statusLabel(w);
    final pron = w['pronunciation']?.toString().trim() ?? '';
    final pos = w['part_of_speech']?.toString().trim() ?? '';
    final meaning = '${w['meaning_vi'] ?? w['meaning_en'] ?? ''}'.trim();
    final example = w['example_sentence']?.toString().trim() ?? '';
    final exampleVi = w['example_translation']?.toString().trim() ?? '';

    final (statusBg, statusFg) = switch (status) {
      'Đã nhớ' => (const Color(0xFFEAF7F4), ToeicColors.teal),
      'Cần ôn' => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
      _ => (const Color(0xFFF1F5F9), const Color(0xFF64748B)),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Dòng 1: Từ tiếng Anh + phiên âm + cụm nút thao tác gọn
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        '${w['word'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ToeicColors.ink,
                        ),
                      ),
                      if (pron.isNotEmpty)
                        Text(
                          pron,
                          style: const TextStyle(
                            fontSize: 13,
                            color: ToeicColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Nghe phát âm',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: c.isPlaying
                        ? null
                        : () => c.playPronunciation('${w['word']}'),
                    icon: const Icon(
                      Icons.volume_up_outlined,
                      size: 20,
                      color: ToeicColors.teal,
                    ),
                  ),
                  IconButton(
                    tooltip: saved ? 'Bỏ đánh dấu' : 'Đánh dấu từ',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed:
                        c.savingIds.contains(c.wordId(w)) ||
                            c.learningError.isNotEmpty
                        ? null
                        : () => c.toggleSaved(w),
                    icon: Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 20,
                      color: saved ? ToeicColors.teal : ToeicColors.muted,
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: PopupMenuButton<String>(
                      tooltip: 'Tùy chọn từ',
                      enabled: !c.editing.value,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      iconSize: 20,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: ToeicColors.muted,
                      ),
                      onSelected: (action) =>
                          action == 'edit' ? editWord(w) : deleteWord(w),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Sửa từ')),
                        PopupMenuItem(value: 'delete', child: Text('Xóa từ')),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Dòng 2: Nghĩa tiếng Việt rõ ràng
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              meaning,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1E293B),
              ),
            ),
          ),

          // Dòng 3: Nhãn trạng thái & loại từ nằm gọn trên 1 hàng
          if (c.learningError.isEmpty || pos.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (c.learningError.isEmpty)
                  _miniTag(status, statusBg, statusFg),
                if (pos.isNotEmpty)
                  _miniTag(
                    pos,
                    const Color(0xFFF8FAFC),
                    const Color(0xFF64748B),
                    bordered: true,
                  ),
              ],
            ),
          ],

          // Dòng 4: Câu ví dụ gọn nhẹ với viền trái mảnh
          if (example.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
              decoration: const BoxDecoration(
                border: Border(
                  left: BorderSide(color: Color(0xFFCBD5E1), width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    example,
                    style: const TextStyle(
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                      color: Color(0xFF334155),
                    ),
                  ),
                  if (exampleVi.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        exampleVi,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: ToeicColors.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniTag(String text, Color bg, Color fg, {bool bordered = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: bordered ? Border.all(color: const Color(0xFFE2E8F0)) : null,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      );

  // Tìm trong danh sách đã lọc đồng thời theo chủ đề và trạng thái học.
  List<Map<String, dynamic>> get words => c.searchFilteredVocabularies(query);
}
