// Hiển thị lịch sử, đánh giá theo 7 Part và gợi ý chọn bài luyện.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/test_controller.dart';
import '../core/api_client.dart';
import 'package:intl/intl.dart';
import 'toeic_theme.dart';

class AiAssessmentPage extends StatefulWidget {
  final Future<Map<String, dynamic>> Function()? loadOverview;
  final ValueChanged<int>? onPractice;
  final Future<Map<String, dynamic>> Function(String? demo)? estimate;
  const AiAssessmentPage({
    super.key,
    this.loadOverview,
    this.onPractice,
    this.estimate,
  });
  @override
  State<AiAssessmentPage> createState() => _AiAssessmentPageState();
}

class _AiAssessmentPageState extends State<AiAssessmentPage> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = false;
  ApiClient? _api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Lấy tổng quan hiện có từ lịch sử và các dự đoán đã lưu.
  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (_data?['source'] is Map &&
          _data!['source']['mode'] == 'synthetic_demo') {
        _data = null;
      }
    });
    try {
      final dynamic result = widget.loadOverview != null
          ? await widget.loadOverview!()
          : await (_api ??= ApiClient()).get('/ai/me/overview');
      if (result is! Map ||
          result['version'] != 'learning_overview_v1' ||
          result['totals'] is! Map ||
          result['parts'] is! List) {
        throw const FormatException('Invalid learning overview');
      }
      if (mounted) setState(() => _data = Map<String, dynamic>.from(result));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              error is ApiException && [401, 403].contains(error.statusCode)
              ? 'Phiên đăng nhập hết hạn. Hãy đăng nhập lại.'
              : 'Chưa tải được lịch sử luyện tập. Hãy kiểm tra kết nối và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Yêu cầu suy luận mới theo lịch sử thật hoặc hồ sơ demo được chọn.
  Future<void> _estimate(String? demo) async {
    if (_loading) return;
    final previous = _data;
    setState(() {
      _loading = true;
      _error = null;
      _data = null;
    });
    try {
      final dynamic result = widget.estimate != null
          ? await widget.estimate!(demo)
          : await (_api ??= ApiClient()).post(
              '/ai/me/part-assessment/experiment',
              demo == null ? {} : {'demo': demo},
            );
      if (result is! Map ||
          result['version'] != 'learning_overview_v1' ||
          result['parts'] is! List ||
          result['totals'] is! Map ||
          result['experiment'] is! Map ||
          result['experiment']['synthetic'] != (demo != null)) {
        throw const FormatException('Invalid experimental profile');
      }
      if (mounted) setState(() => _data = Map<String, dynamic>.from(result));
    } catch (_) {
      if (mounted) {
        setState(() {
          _data = previous;
          _error =
              'Chưa tải được hồ sơ thử nghiệm. Dữ liệu đã tải được giữ nguyên.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Mở danh sách đề theo Part; hồ sơ demo không dùng để bắt đầu bài thật.
  void _practice(int part) {
    if ((_data?['source'] as Map?)?['mode'] == 'synthetic_demo') return;
    if (widget.onPractice != null) {
      widget.onPractice!(part);
      return;
    }
    if (Get.isRegistered<TestController>()) {
      final controller = Get.find<TestController>();
      if (controller.isTestActive) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Hãy hoàn tất bài đang làm trước khi chọn bài luyện mới.',
            ),
          ),
        );
        return;
      }
      controller.setFilter(part);
    }
    Get.toNamed('/test', arguments: {'part': part}, preventDuplicates: false);
  }

  List<Map<String, dynamic>> _maps(dynamic value) => (value as List? ?? [])
      .whereType<Map>()
      .map((r) => Map<String, dynamic>.from(r))
      .toList();

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null
        ? 'Chưa ghi nhận'
        : DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal());
  }

  List<Map<String, dynamic>> _parts(dynamic value) {
    final available = _maps(value);
    return [
      for (var part = 1; part <= 7; part++)
        available.firstWhere(
          (item) => item['part'] == part,
          orElse: () => <String, dynamic>{
            'part': part,
            'total': 0,
            'answered': 0,
            'incorrect': 0,
            'unanswered': 0,
            'repeat_answers': 0,
          },
        ),
    ];
  }

  Color _levelColor(String? level) {
    switch (level) {
      case 'good':
        return const Color(0xFF15803D);
      case 'needs_improvement':
        return ToeicColors.error;
      case 'developing':
        return ToeicColors.teal;
      default:
        return ToeicColors.muted;
    }
  }

  Color _levelBgColor(String? level) {
    switch (level) {
      case 'good':
        return const Color(0xFFF0FDF4);
      case 'needs_improvement':
        return const Color(0xFFFEF2F2);
      case 'developing':
        return ToeicColors.mint;
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  Widget _badge(String text, {Color? fg, Color? bg}) {
    final color = fg ?? ToeicColors.muted;
    final background = bg ?? const Color(0xFFF1F5F9);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _statBox(String label, String value, {Color? valueColor}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: ToeicColors.background,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: ToeicColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: ToeicColors.muted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: valueColor ?? ToeicColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Thẻ từng Part: lịch sử, xác suất AI nếu có và nút luyện tiếp.
  Widget _partCard(Map<String, dynamic> part) {
    final first = part['first_answers'] as Map? ?? {};
    final trend = part['trend'] as Map? ?? {};
    final ai = part['ai'] as Map? ?? {};
    final aiLabel = ai['ability_label']?.toString();
    final aiLevel = ai['ability_level']?.toString();
    final recorded =
        ai['status'] == 'ready' || ai['status'] == 'experimental_unvalidated';
    final prob = recorded && ai['probability'] is num
        ? (ai['probability'] as num).toDouble()
        : null;
    final count = (first['answered'] as num? ?? 0).toInt();
    final firstRate = (first['correct_rate'] as num?)?.toDouble();
    final history = _maps(part['history_points']);
    final synthetic = (_data?['source'] as Map?)?['mode'] == 'synthetic_demo';
    final canPractice = part['practice_available'] == true && !synthetic;
    final practiceBtn = OutlinedButton(
      onPressed: canPractice
          ? () => _practice((part['part'] as num).toInt())
          : null,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      child: Text(
        part['practice_available'] == true
            ? 'Luyện Part ${part['part']}'
            : 'Chưa có đề',
        style: const TextStyle(fontSize: 12),
      ),
    );
    final hasHistory =
        (part['total'] as num? ?? 0) > 0 ||
        (part['answered'] as num? ?? 0) > 0 ||
        (part['unanswered'] as num? ?? 0) > 0;

    if (!hasHistory) {
      return Card(
        key: ValueKey('part-assessment-${part['part']}'),
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Part ${part['part']}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(width: 8),
                  _badge('Chưa có dữ liệu'),
                ],
              ),
              practiceBtn,
            ],
          ),
        ),
      );
    }

    final comparable =
        trend['status'] == 'descriptive_comparison' &&
        trend['previous_attempt_id'] != null &&
        trend['recent_attempt_id'] != null &&
        trend['previous_attempt_id'] != trend['recent_attempt_id'] &&
        trend['previous_rate'] is num &&
        trend['recent_rate'] is num;
    final String statusText = count < 10
        ? 'Mới làm $count/10 câu'
        : aiLabel != null && aiLabel.isNotEmpty
        ? aiLabel
        : ai['status'] == 'unavailable'
        ? 'AI tạm ngưng'
        : 'Đã có thống kê';
    final Color accent = count < 10
        ? ToeicColors.coral
        : _levelColor(aiLevel);
    final Color accentBg = count < 10
        ? ToeicColors.peach
        : _levelBgColor(aiLevel);
    final double barValue = (firstRate ?? prob ?? 0.0).clamp(0.0, 1.0);

    return Card(
      key: ValueKey('part-assessment-${part['part']}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'Part ${part['part']}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                _badge(statusText, fg: accent, bg: accentBg),
                practiceBtn,
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: barValue,
              minHeight: 5,
              backgroundColor: ToeicColors.line,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
            const SizedBox(height: 6),
            Text(
              [
                if (count > 0)
                  'Đã làm đúng ${first['correct']}/$count câu'
                else
                  'Chưa có câu trả lời',
                if (comparable)
                  'Lần trước → lần này: ${trend['previous_correct'] ?? ''}/${trend['previous_answered'] ?? ''} → ${trend['recent_correct'] ?? ''}/${trend['recent_answered'] ?? ''} câu đúng',
              ].join(' · '),
              style: const TextStyle(fontSize: 12, color: ToeicColors.muted),
            ),
            if (history.isNotEmpty)
              ExpansionTile(
                key: ValueKey('part-history-${part['part']}'),
                tilePadding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                title: Text(
                  'Lịch sử ${history.length} lượt làm',
                  style: const TextStyle(
                    fontSize: 12,
                    color: ToeicColors.muted,
                  ),
                ),
                children: [
                  for (final point in history)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Lượt ${point['attempt_id']} · ${_date(point['end_time'])}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      subtitle: Text(
                        'Đúng ${point['correct']}/${point['answered']} câu · bỏ trống ${point['unanswered']}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final totals = data?['totals'] as Map? ?? {};
    final recommendations = _maps(data?['recommendations']);
    final experiment = data?['experiment'] as Map?;
    final aiRanking = data?['ai_ranking'] as Map?;
    final synthetic = (data?['source'] as Map?)?['mode'] == 'synthetic_demo';
    final order = _maps(
      experiment?['order_low_to_high'] ?? aiRanking?['order_low_to_high'],
    );
    final String? demoId = (data?['demo'] as Map?)?['id'] as String?;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đánh giá năng lực'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Làm mới',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(14),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(),
              ),
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(onPressed: _load, child: const Text('Thử lại')),
            ],
            if (widget.estimate != null)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loading ? null : () => _estimate(null),
                    icon: const Icon(Icons.analytics_outlined, size: 16),
                    label: const Text('Phân tích năng lực AI (LightGBM)'),
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButton<String>(
                      isExpanded: true,
                      isDense: true,
                      hint: const Text(
                        'Dữ liệu minh họa (Demo)',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: synthetic ? demoId : null,
                      onChanged: _loading
                          ? null
                          : (value) {
                              if (value != null) _estimate(value);
                            },
                      items: const [
                        DropdownMenuItem(
                          value: 'new',
                          child: Text(
                            'Demo 01: chưa có lịch sử',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'single',
                          child: Text(
                            'Demo 02: một Part',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'seven',
                          child: Text(
                            'Demo 03: bảy Part, nhiều lượt',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (synthetic)
                    TextButton(
                      onPressed: _loading ? null : _load,
                      child: const Text('Về lịch sử thật'),
                    ),
                ],
              ),
            if (synthetic)
              const Card(
                color: ToeicColors.peach,
                margin: EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(
                    'DỮ LIỆU GIẢ LẬP — Đang xem hồ sơ minh họa.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            if (data != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _statBox(
                            'Số bài đã làm',
                            '${totals['attempts'] ?? 0} bài',
                          ),
                          const SizedBox(width: 8),
                          _statBox(
                            'Số câu trả lời đúng',
                            '${totals['correct'] ?? 0}/${totals['answered'] ?? 0} câu',
                            valueColor: ToeicColors.teal,
                          ),
                        ],
                      ),
                      if (order.length >= 2) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: const Color(0xFFBBF7D0),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Part tốt nhất hiện tại',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF15803D),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Part ${order.last['part']}',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: const Color(0xFFFECACA),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Cần tập trung ôn',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: ToeicColors.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Part ${order.first['part']}',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: ToeicColors.error,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else if ((data['summary']?.toString() ?? '')
                          .isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          data['summary'].toString(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: ToeicColors.ink,
                          ),
                        ),
                      ],
                      if (experiment != null && order.length < 2) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Chưa đủ hai Part đạt 10 câu mới để xếp hạng mạnh/yếu.',
                          style: TextStyle(
                            fontSize: 12,
                            color: ToeicColors.muted,
                          ),
                        ),
                      ],
                      if (experiment?['status'] ==
                          'model_unavailable_or_partial') ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Một phần hoặc toàn bộ dịch vụ AI chưa sẵn sàng.',
                          style: TextStyle(
                            fontSize: 12,
                            color: ToeicColors.coral,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (recommendations.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Gợi ý ôn tập',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                for (final item in recommendations)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['title'].toString(),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item['reason'].toString(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: ToeicColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: synthetic
                                ? null
                                : () =>
                                      _practice((item['part'] as num).toInt()),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('Chọn bài luyện'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Text(
                'Năng lực 7 Part',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              for (final part in _parts(data['parts'])) _partCard(part),
            ],
          ],
        ),
      ),
    );
  }
}
