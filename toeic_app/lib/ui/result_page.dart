// Giao diện kết quả dùng chung: thống kê, nhận xét và xem lại từng câu.
import 'study_network_image.dart';
import 'learning_exposure.dart';
import 'dart:async';
import '../services/learning_event_queue.dart';
import 'part7_review_group.dart';
import 'attempt_feedback_card.dart';
import '../core/api_config.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'toeic_theme.dart';
import 'toeic_widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:get_storage/get_storage.dart';

class ResultPage extends StatefulWidget {
  final String title;
  final int correct, total, minutes;
  final List<Map<String, dynamic>> answers;
  final String? notice;
  final Map<String, dynamic>? grading;
  final List<Widget> actions;
  final ValueChanged<int>? onPracticePart;
  final VoidCallback? onBack;
  const ResultPage({
    super.key,
    required this.title,
    required this.correct,
    required this.total,
    required this.minutes,
    required this.answers,
    this.notice,
    this.grading,
    this.actions = const [],
    this.onPracticePart,
    this.onBack,
  });
  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  String filter = 'all';
  AudioPlayer? _player;
  String? _audioUrl;
  bool _loadingAudio = false;
  StreamSubscription<PlayerState>? _audioEventSubscription;
  bool _audioEventRecorded = false;
  Map<String, dynamic>? _audioAnswer;

  String _media(dynamic value) {
    final path = value?.toString().trim() ?? '';
    if (path.isEmpty) return '';
    return resolveMediaUrl(
      path,
      apiBaseUrl: resolveApiBaseUrl(
        storedBaseUrl: GetStorage().read('api_base_url'),
      ),
    );
  }

  // Nghe lại audio và ghi nhận sự kiện nghe trong lúc xem đáp án.
  Future<void> _play(String url, Map<String, dynamic> answer) async {
    if (_loadingAudio) return;
    final player = _player ??= AudioPlayer();
    _audioAnswer = answer;
    _audioEventSubscription ??= player.playerStateStream.listen((state) {
      if (!state.playing ||
          state.processingState == ProcessingState.completed) {
        _audioEventRecorded = false;
      }
      final a = _audioAnswer;
      if (!_audioEventRecorded &&
          state.playing &&
          state.processingState == ProcessingState.ready &&
          a != null) {
        _audioEventRecorded = true;
        final attempt = int.tryParse('${a['attempt_id']}'),
            q = int.tryParse('${a['question_id']}');
        if (attempt != null && q != null) {
          unawaited(
            LearningEventQueue.instance.enqueue(
              'AUDIO_PLAYED',
              attemptId: attempt,
              questionId: q,
              questionVersion: a['question_version']?.toString(),
              payload: {
                'audio_url': a['material_audio'] ?? a['audio_url'],
                'phase': 'review',
                'position_ms': player.position.inMilliseconds,
              },
            ),
          );
        }
      }
    });
    try {
      if (_audioUrl != url) {
        setState(() {
          _loadingAudio = true;
          _audioUrl = url;
        });
        await player.stop();
        await player.setUrl(url);
        if (!mounted) return;
        setState(() => _loadingAudio = false);
      } else if (player.playing &&
          player.processingState != ProcessingState.completed) {
        await player.pause();
        return;
      }
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }
      await player.play();
    } catch (_) {
      if (mounted) {
        setState(() {
          _audioUrl = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không phát được bài nghe. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingAudio = false);
    }
  }

  @override
  void dispose() {
    _audioEventSubscription?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Widget _audio(String url, Map<String, dynamic> answer) =>
      StreamBuilder<PlayerState>(
        stream: _player?.playerStateStream,
        builder: (context, snapshot) {
          final active = _audioUrl == url;
          final playing =
              active &&
              (_player?.playing ?? false) &&
              _player?.processingState != ProcessingState.completed;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton.filled(
                    tooltip: playing ? 'Tạm dừng' : 'Nghe lại',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFE0F7F3),
                      foregroundColor: ToeicColors.teal,
                      side: const BorderSide(color: Color(0xFFA7E8DC)),
                    ),
                    onPressed: _loadingAudio ? null : () => _play(url, answer),
                    icon: _loadingAudio && active
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: ToeicColors.teal,
                            ),
                          )
                        : Icon(
                            playing ? Icons.pause : Icons.play_arrow,
                            color: ToeicColors.teal,
                          ),
                  ),
                  const SizedBox(width: 12),
                  const Text('Nghe lại bài nghe'),
                ],
              ),
              if (active && _player != null)
                StreamBuilder<Duration>(
                  stream: _player!.positionStream,
                  builder: (context, position) {
                    final duration =
                        _player!.duration?.inMilliseconds.toDouble() ?? 0;
                    return Slider(
                      value: (position.data?.inMilliseconds.toDouble() ?? 0)
                          .clamp(0, duration > 0 ? duration : 1),
                      max: duration > 0 ? duration : 1,
                      onChanged: duration > 0 && !_loadingAudio
                          ? (value) => _player!.seek(
                              Duration(milliseconds: value.toInt()),
                            )
                          : null,
                    );
                  },
                ),
            ],
          );
        },
      );
  @override
  Widget build(BuildContext context) {
    // Đọc điểm ước tính do backend trả về, có thể chỉ đủ một section.
    final toeic = Map<String, dynamic>.from(
      widget.grading?['toeic'] as Map? ?? {},
    );
    final estimatedTotal = toeic['total'];
    final listeningScore = toeic['listening'];
    final readingScore = toeic['reading'];
    final estimatedScore = estimatedTotal ?? listeningScore ?? readingScore;
    final estimatedMax = estimatedTotal != null ? 990 : 495;
    // Đếm riêng câu sai và bỏ trống để trình bày kết quả rõ hơn.
    final blank = widget.answers
        .where(
          (answer) => (answer['user_answer']?.toString() ?? '').trim().isEmpty,
        )
        .length;
    final incorrect = widget.answers
        .where(
          (answer) =>
              (answer['user_answer']?.toString() ?? '').trim().isNotEmpty &&
              answer['is_correct'] != true,
        )
        .length;
    final partResults = (widget.grading?['parts'] as List? ?? [])
        .map((part) => Map<String, dynamic>.from(part))
        .toList();
    // Bộ lọc xem tất cả, câu không đúng hoặc câu bỏ trống.
    final indexed = widget.answers.asMap().entries.where((entry) {
      if (filter == 'wrong') return entry.value['is_correct'] != true;
      if (filter == 'blank') {
        return (entry.value['user_answer']?.toString() ?? '').isEmpty;
      }
      return true;
    }).toList();
    final noticeText =
        widget.notice ??
        (estimatedScore != null
            ? 'Điểm TOEIC ước tính để luyện tập, không phải điểm chính thức ETS.'
            : null);
    final scaffold = Scaffold(
      appBar: AppBar(
        leading: widget.onBack == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Quay lại',
                onPressed: widget.onBack,
              ),
        title: Text('Kết quả: ${widget.title}'),
      ),
      body: SingleChildScrollView(
        child: StudyPage(
          maxWidth: widget.answers.any((a) => studyInt(a['part_number']) == 7)
              ? 1400
              : 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (estimatedScore != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: ToeicColors.mint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Wrap(
                            spacing: 24,
                            runSpacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'TOEIC ước tính',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: ToeicColors.teal,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$estimatedScore/$estimatedMax',
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      color: ToeicColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                              if (listeningScore != null)
                                _summary(
                                  '$listeningScore/495',
                                  'Listening ước tính',
                                ),
                              if (readingScore != null)
                                _summary(
                                  '$readingScore/495',
                                  'Reading ước tính',
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: _statBox(
                              '${widget.correct}/${widget.total}',
                              'Câu trả lời đúng',
                              color: ToeicColors.teal,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _statBox(
                              '${widget.minutes} phút',
                              'Thời gian làm bài',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          StudyTag(
                            'Đúng: ${widget.correct}',
                            color: ToeicColors.teal,
                            background: ToeicColors.mint,
                          ),
                          StudyTag(
                            'Sai: $incorrect',
                            color: ToeicColors.coral,
                            background: ToeicColors.peach,
                          ),
                          StudyTag('Bỏ trống: $blank'),
                        ],
                      ),
                      if (noticeText != null && noticeText.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          noticeText,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (widget.actions.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: widget.actions,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (partResults.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  'Kết quả từng Part',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                for (final part in partResults)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Part ${part['part_number']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${part['correct']}/${part['total']} đúng',
                                style: const TextStyle(
                                  color: ToeicColors.teal,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: studyInt(part['score']) / 100,
                            color: ToeicColors.teal,
                            backgroundColor: ToeicColors.mint,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Sai: ${part['incorrect']} · Bỏ trống: ${part['unanswered']}',
                            style: const TextStyle(
                              color: ToeicColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (widget.grading?['feedback'] is Map) ...[
                const SizedBox(height: 18),
                AttemptFeedbackCard(
                  feedback: Map<String, dynamic>.from(
                    widget.grading!['feedback'],
                  ),
                  onPractice: widget.onPracticePart,
                ),
              ],
              const SizedBox(height: 26),
              Text(
                'Xem lại câu trả lời',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final item in const [
                    ('all', 'Tất cả'),
                    ('wrong', 'Cần xem lại'),
                    ('blank', 'Bỏ trống'),
                  ])
                    ChoiceChip(
                      label: Text(item.$2),
                      selected: filter == item.$1,
                      onSelected: (_) => setState(() => filter = item.$1),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (indexed.isEmpty)
                const StudyEmpty(
                  title: 'Không có câu trong mục này',
                  message: 'Chọn bộ lọc khác để xem đáp án.',
                ),
              ..._reviews(context, indexed),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Get.offAllNamed('/home'),
                  icon: const Icon(Icons.grid_view_outlined, size: 18),
                  label: const Text('Về trang chủ'),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
    if (widget.onBack == null) return scaffold;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack!();
      },
      child: scaffold,
    );
  }

  int _number(Map<String, dynamic> answer, int index) => studyInt(
    answer['source_question_number'] ?? answer['order_in_test'] ?? index + 1,
  );

  // Gom câu Part 7 theo nhóm đoạn văn để xem lại cùng nhau.
  List<Widget> _reviews(
    BuildContext context,
    List<MapEntry<int, Map<String, dynamic>>> entries,
  ) {
    final grouped = <String, List<MapEntry<int, Map<String, dynamic>>>>{};
    for (final entry in entries) {
      final a = entry.value;
      final key = studyInt(a['part_number']) == 7
          ? 'part7:${a['group_id'] ?? a['passage_id'] ?? (a['passages'] as List? ?? []).map((p) => p['passage_id'] ?? p['image_url']).join('|')}'
          : 'question:${entry.key}';
      final safeKey = key == 'part7:' ? 'question:${entry.key}' : key;
      grouped.putIfAbsent(safeKey, () => []).add(entry);
    }
    return grouped.entries.map((group) {
      final first = group.value.first;
      Widget content;
      if (group.key.startsWith('part7:')) {
        final a = first.value;
        final passages = (a['passages'] as List? ?? [])
            .map((p) => Map<String, dynamic>.from(p))
            .toList();
        if (passages.isEmpty) {
          passages.add({
            'title': a['passage_title'],
            'content': a['passage_content'],
            'image_url': a['passage_image_url'],
            'translation': a['passage_translation'],
            'explanation': a['passage_explanation'],
          });
        }
        final all = widget.answers
            .asMap()
            .entries
            .where(
              (e) =>
                  studyInt(e.value['part_number']) == 7 &&
                  (a['group_id'] != null
                      ? e.value['group_id'] == a['group_id']
                      : a['passage_id'] != null
                      ? e.value['passage_id'] == a['passage_id']
                      : group.value.contains(e)),
            )
            .toList();
        final numbers = all.map((e) => _number(e.value, e.key)).toList()
          ..sort();
        final label = numbers.isEmpty
            ? 'Part 7'
            : numbers.length == 1
            ? 'Câu ${numbers.first}'
            : 'Câu ${numbers.first}–${numbers.last}';
        content = Part7ReviewGroup(
          label: label,
          passages: passages,
          mediaUrl: _media,
          questions: group.value
              .map((e) => _question(context, e.key, e.value))
              .toList(),
        );
      } else {
        content = _question(context, first.key, first.value);
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: content,
      );
    }).toList();
  }

  // Tô màu đáp án đúng và đáp án người học đã chọn.
  Widget _readingChoice(dynamic choice, String chosen, String correct) {
    final label = (choice['choice_label'] ?? choice['label']).toString();
    final isCorrect = label == correct, selected = label == chosen;
    final color = isCorrect
        ? ToeicColors.teal
        : selected
        ? ToeicColors.coral
        : ToeicColors.ink;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isCorrect
            ? ToeicColors.mint
            : selected
            ? ToeicColors.peach
            : Colors.white,
        border: Border.all(
          color: isCorrect || selected ? color : const Color(0xFFDCE3E8),
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: isCorrect || selected
                ? color
                : const Color(0xFFF0F3F5),
            child: Text(
              label,
              style: TextStyle(
                color: isCorrect || selected ? Colors.white : color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (choice['choice_text'] ?? choice['text'] ?? '').toString(),
                  style: const TextStyle(fontSize: 15, height: 1.6),
                ),
                if (selected || isCorrect) ...[
                  const SizedBox(height: 5),
                  Text(
                    selected && isCorrect
                        ? 'Bạn chọn · Đáp án đúng'
                        : selected
                        ? 'Bạn chọn'
                        : 'Đáp án đúng',
                    style: TextStyle(
                      fontSize: 12,
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(String value, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: ToeicColors.muted, fontSize: 12),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: ToeicColors.ink,
        ),
      ),
    ],
  );

  Widget _statBox(String value, String label, {Color? color}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F8FA),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: ToeicColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color ?? ToeicColors.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: ToeicColors.muted),
        ),
      ],
    ),
  );
  // Dựng phần xem lại một câu, gồm đáp án và nội dung giải thích.
  Widget _question(
    BuildContext context,
    int index,
    Map<String, dynamic> answer,
  ) {
    final correct = answer['is_correct'] == true;
    final chosen = answer['user_answer']?.toString() ?? '';
    final key = answer['correct_answer']?.toString() ?? '';
    final choices = answer['choices'] as List? ?? [];
    final part = studyInt(answer['part_number']);
    final audio = _media(answer['material_audio'] ?? answer['audio_url']);
    final images = [answer['image_url'], answer['group_image_url']]
        .where((value) => value != null && value.toString().trim().isNotEmpty)
        .map(_media)
        .toSet();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'CÂU ${part == 7 ? _number(answer, index) : index + 1}',
                  style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                    color: ToeicColors.muted,
                  ),
                ),
                const Spacer(),
                StudyTag(
                  correct
                      ? 'Đúng'
                      : chosen.isEmpty
                      ? 'Bỏ trống'
                      : 'Cần xem lại',
                  color: correct ? ToeicColors.teal : ToeicColors.coral,
                  background: correct ? ToeicColors.mint : ToeicColors.peach,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (part >= 1 && part <= 4) ...[
              if (audio.isNotEmpty) ...[
                _audio(audio, answer),
                const SizedBox(height: 12),
              ],
              for (final image
                  in studyShowsQuestionImage(answer) ? images : <String>{})
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: ZoomableStudyImage(url: image, maxHeight: 200),
                ),
            ],
            Text(
              answer['question_text']?.toString() ?? '',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                Text(
                  'Bạn chọn: ${chosen.isEmpty ? '—' : chosen}',
                  style: const TextStyle(color: ToeicColors.muted),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Đáp án đúng: ',
                      style: TextStyle(color: ToeicColors.teal),
                    ),
                    Text(
                      key,
                      style: const TextStyle(
                        color: ToeicColors.teal,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (choices.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final choice in choices)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: part == 7
                      ? _readingChoice(choice, chosen, key)
                      : Text(
                          '${choice['choice_label'] ?? choice['label']}. ${choice['choice_text'] ?? choice['text'] ?? ''}',
                          style: TextStyle(
                            color:
                                (choice['choice_label'] ?? choice['label']) ==
                                    key
                                ? ToeicColors.teal
                                : ToeicColors.ink,
                            fontWeight:
                                (choice['choice_label'] ?? choice['label']) ==
                                    key
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                ),
            ],
            if ((answer['explanation']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: ToeicColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.lightbulb_outline,
                          size: 18,
                          color: ToeicColors.teal,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          answer['part_number'].toString() == '2'
                              ? 'Lời giải tiếng Việt'
                              : 'Giải thích',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LearningExplanationExposure(
                      key: ValueKey(
                        'explanation_${answer['attempt_id']}_${answer['question_id']}',
                      ),
                      answer: answer,
                      child: Text(
                        answer['explanation'].toString(),
                        style: const TextStyle(height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
