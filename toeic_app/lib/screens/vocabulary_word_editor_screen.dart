import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/vocabulary_controller.dart';
import '../ui/toeic_theme.dart';
import '../ui/toeic_widgets.dart';
import 'vocabulary_topic_screen.dart';

class VocabularyWordEditorScreen extends StatefulWidget {
  final VocabularyController controller;
  final Map<String, dynamic>? word;
  const VocabularyWordEditorScreen({
    super.key,
    required this.controller,
    this.word,
  });
  @override
  State<VocabularyWordEditorScreen> createState() =>
      _VocabularyWordEditorScreenState();
}

class _VocabularyWordEditorScreenState
    extends State<VocabularyWordEditorScreen> {
  final form = GlobalKey<FormState>();
  late final fields = {
    for (final key in [
      'word',
      'meaning_vi',
      'pronunciation',
      'part_of_speech',
      'example_sentence',
      'example_translation',
    ])
      key: TextEditingController(text: widget.word?[key]?.toString() ?? ''),
  };
  final searchController = TextEditingController();
  late int? topicId =
      int.tryParse('${widget.word?['topic_id']}') ??
      widget.controller.selectedTopicId;
  int activeTab = 1; // 1: Tìm trong cơ sở dữ liệu (mặc định), 0: Tạo từ mới
  String dictionaryFilter = 'not_added'; // not_added, added, all
  String searchQuery = '';
  bool loadingDictionary = false;
  List<Map<String, dynamic>> dictionaryWords = const [];
  final Set<String> addingWords = <String>{};
  String? error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.word == null) {
      _loadDictionary();
    }
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDictionary([String query = '']) async {
    setState(() => loadingDictionary = true);
    final rows = await widget.controller.searchDictionary(query);
    if (!mounted) return;
    setState(() {
      dictionaryWords = rows;
      loadingDictionary = false;
    });
  }

  Future<void> _addFromDictionary(Map<String, dynamic> item) async {
    final wordText = (item['word']?.toString() ?? '').trim();
    if (wordText.isEmpty || addingWords.contains(wordText.toLowerCase())) {
      return;
    }
    setState(() {
      addingWords.add(wordText.toLowerCase());
      error = null;
    });
    final message = await widget.controller.saveWord({
      'word': wordText,
      'meaning_vi': (item['meaning_vi']?.toString() ?? '').trim(),
      'pronunciation': (item['pronunciation']?.toString() ?? '').trim(),
      'part_of_speech': (item['part_of_speech']?.toString() ?? '').trim(),
      'example_sentence': (item['example_sentence']?.toString() ?? '').trim(),
      'example_translation':
          (item['example_translation']?.toString() ?? '').trim(),
      'topic_id': topicId,
    });
    if (!mounted) return;
    setState(() {
      addingWords.remove(wordText.toLowerCase());
      if (message != null) error = message;
    });
    if (message == null) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã thêm "$wordText" vào sổ từ của bạn.'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    final message = await widget.controller.saveWord(
      {
        for (final entry in fields.entries) entry.key: entry.value.text.trim(),
        'topic_id': topicId,
        if (widget.word?['meaning_en'] != null)
          'meaning_en': widget.word!['meaning_en'],
      },
      vocabId: widget.word == null
          ? null
          : widget.controller.wordId(widget.word!),
    );
    if (!mounted) return;
    if (message == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        saving = false;
        error = message;
      });
    }
  }

  Widget field(
    String key,
    String label, {
    bool required = false,
    int maxLength = 255,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: fields[key],
      enabled: !saving,
      maxLength: maxLength,
      maxLines: lines,
      decoration: InputDecoration(labelText: label),
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? 'Vui lòng nhập $label.'
          : null,
    ),
  );

  Widget _topicSelector() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Obx(
        () => DropdownButtonFormField<int>(
          key: ValueKey('${widget.controller.topics.length}:$topicId'),
          initialValue: widget.controller.topics.any(
            (topic) => int.parse('${topic['topic_id']}') == topicId,
          )
              ? topicId
              : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Chủ đề lưu vào sổ'),
          items: [
            const DropdownMenuItem<int>(
              value: null,
              child: Text('Chưa có chủ đề'),
            ),
            for (final topic in widget.controller.topics)
              DropdownMenuItem(
                value: int.parse('${topic['topic_id']}'),
                child: Text(
                  '${topic['topic_name']}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: saving ? null : (value) => setState(() => topicId = value),
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: saving
              ? null
              : () async {
                  await editVocabularyTopic(context, widget.controller);
                },
          icon: const Icon(Icons.add),
          label: const Text('Tạo chủ đề mới'),
        ),
      ),
    ],
  );

  Widget _tabSelector() => Container(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: Colors.grey.shade300),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => setState(() => activeTab = 1),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: activeTab == 1
                        ? ToeicColors.teal
                        : Colors.transparent,
                    width: 2.5,
                  ),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                'Tìm trong cơ sở dữ liệu',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: activeTab == 1 ? ToeicColors.teal : ToeicColors.muted,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: () => setState(() => activeTab = 0),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: activeTab == 0
                        ? ToeicColors.teal
                        : Colors.transparent,
                    width: 2.5,
                  ),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                'Tạo từ mới',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: activeTab == 0 ? ToeicColors.teal : ToeicColors.muted,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _dictionaryTab() {
    final searched = dictionaryWords.where((item) {
      if (searchQuery.isEmpty) return true;
      final q = searchQuery.toLowerCase();
      final word = (item['word']?.toString() ?? '').toLowerCase();
      final meaning = (item['meaning_vi']?.toString() ?? '').toLowerCase();
      final topic = (item['topic_name']?.toString() ?? '').toLowerCase();
      return word.contains(q) || meaning.contains(q) || topic.contains(q);
    }).toList();
    bool alreadyInNotebook(Map<String, dynamic> item) =>
        widget.controller.hasWordInNotebook(item['word']?.toString() ?? '');
    final addedCount = searched.where(alreadyInNotebook).length;
    final notAddedCount = searched.length - addedCount;
    final filtered = searched.where((item) {
      final added = alreadyInNotebook(item);
      return dictionaryFilter == 'all' ||
          (dictionaryFilter == 'added' && added) ||
          (dictionaryFilter == 'not_added' && !added);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _topicSelector(),
        const SizedBox(height: 8),
        TextField(
          controller: searchController,
          onChanged: (value) {
            setState(() => searchQuery = value.trim());
            _loadDictionary(value.trim());
          },
          decoration: InputDecoration(
            hintText: 'Tìm kiếm từ hoặc nghĩa tiếng Việt...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm',
                    onPressed: () {
                      searchController.clear();
                      setState(() => searchQuery = '');
                      _loadDictionary('');
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: Text('Tất cả (${searched.length})'),
                selected: dictionaryFilter == 'all',
                onSelected: (_) => setState(() => dictionaryFilter = 'all'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Chưa có trong sổ ($notAddedCount)'),
                selected: dictionaryFilter == 'not_added',
                onSelected: (_) =>
                    setState(() => dictionaryFilter = 'not_added'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Đã có trong sổ ($addedCount)'),
                selected: dictionaryFilter == 'added',
                onSelected: (_) => setState(() => dictionaryFilter = 'added'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (loadingDictionary)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            alignment: Alignment.center,
            child: Column(
              children: [
                const Icon(
                  Icons.search_outlined,
                  size: 44,
                  color: ToeicColors.muted,
                ),
                const SizedBox(height: 12),
                Text(
                  searchQuery.isEmpty
                      ? dictionaryFilter == 'not_added'
                            ? 'Không còn từ nào chưa có trong sổ.'
                            : dictionaryFilter == 'added'
                            ? 'Chưa có từ nào trong sổ thuộc danh sách này.'
                            : 'Tìm kiếm từ trong cơ sở dữ liệu'
                      : 'Không tìm thấy "$searchQuery" trong từ điển TOEIC.',
                  style: const TextStyle(
                    color: ToeicColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (searchQuery.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      fields['word']!.text = searchQuery;
                      setState(() => activeTab = 0);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text('Tự tạo từ "$searchQuery"'),
                  ),
                ],
              ],
            ),
          )
        else
          Obx(() {
            // Rebuilds when widget.controller.vocabularies updates after adding a word
            final _ = widget.controller.vocabularies.length;
            return Column(
              children: [
                for (final item in filtered)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            '${item['word'] ?? ''}',
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          if ('${item['pronunciation'] ?? ''}'
                                              .isNotEmpty)
                                            Text(
                                              '${item['pronunciation']}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: ToeicColors.muted,
                                              ),
                                            ),
                                          if ('${item['part_of_speech'] ?? ''}'
                                              .isNotEmpty)
                                            StudyTag(
                                              '${item['part_of_speech']}',
                                            ),
                                          if ('${item['topic_name'] ?? ''}'
                                              .isNotEmpty)
                                            StudyTag(
                                              '${item['topic_name']}',
                                              color: ToeicColors.teal,
                                              background: ToeicColors.mint,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${item['meaning_vi'] ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: 'Nghe phát âm',
                                  onPressed: () =>
                                      widget.controller.playPronunciation(
                                    '${item['word'] ?? ''}',
                                  ),
                                  icon: const Icon(
                                    Icons.volume_up_outlined,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Builder(
                                  builder: (context) {
                                    final wordStr =
                                        '${item['word'] ?? ''}'.trim();
                                    final alreadyInNotebook = widget.controller
                                        .hasWordInNotebook(wordStr);
                                    final isAdding = addingWords.contains(
                                      wordStr.toLowerCase(),
                                    );
                                    if (alreadyInNotebook) {
                                      return const Chip(
                                        avatar: Icon(
                                          Icons.check,
                                          size: 16,
                                          color: ToeicColors.teal,
                                        ),
                                        label: Text(
                                          'Đã có trong sổ',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: ToeicColors.teal,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        backgroundColor: ToeicColors.mint,
                                        side: BorderSide.none,
                                      );
                                    }
                                    return FilledButton.icon(
                                      onPressed: isAdding
                                          ? null
                                          : () => _addFromDictionary(item),
                                      icon: const Icon(Icons.add, size: 18),
                                      label: Text(
                                        isAdding ? 'Đang thêm…' : 'Thêm',
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                            if ('${item['example_sentence'] ?? ''}'
                                .isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Ví dụ: ${item['example_sentence']}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: ToeicColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
      ],
    );
  }

  Widget _createWordForm() => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Từ và nghĩa được lưu riêng trong tài khoản của bạn.'),
        const SizedBox(height: 20),
        field('word', 'Từ tiếng Anh', required: true),
        field(
          'meaning_vi',
          'Nghĩa tiếng Việt',
          required: true,
          maxLength: 3000,
          lines: 3,
        ),
        _topicSelector(),
        field('pronunciation', 'Phiên âm (tùy chọn)'),
        field('part_of_speech', 'Loại từ (tùy chọn)', maxLength: 50),
        field(
          'example_sentence',
          'Câu ví dụ (tùy chọn)',
          maxLength: 3000,
          lines: 3,
        ),
        field(
          'example_translation',
          'Dịch ví dụ (tùy chọn)',
          maxLength: 3000,
          lines: 3,
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton.icon(
          onPressed: saving ? null : save,
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Đang lưu…' : 'Lưu từ'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.word == null ? 'Thêm từ vào sổ' : 'Sửa từ vựng'),
      ),
      body: SingleChildScrollView(
        child: StudyPage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.word == null) ...[
                _tabSelector(),
                const SizedBox(height: 20),
              ],
              if (widget.word != null || activeTab == 0)
                _createWordForm()
              else
                _dictionaryTab(),
            ],
          ),
        ),
      ),
    ),
  );
}
