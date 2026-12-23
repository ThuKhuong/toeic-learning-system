import 'dart:async';
import 'package:flutter/material.dart';
import '../services/learning_event_queue.dart';

/// Records actual viewport exposure, not widget construction or confirmed reading.
class LearningExplanationExposure extends StatefulWidget {
  final Map<String, dynamic> answer;
  final Widget child;
  final LearningEventQueue? events;
  const LearningExplanationExposure({
    super.key,
    required this.answer,
    required this.child,
    this.events,
  });
  @override
  State<LearningExplanationExposure> createState() =>
      _LearningExplanationExposureState();
}

class _LearningExplanationExposureState
    extends State<LearningExplanationExposure> {
  ScrollPosition? _scroll;
  bool _sent = false;
  void _schedule() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _check();
  });
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.removeListener(_schedule);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.addListener(_schedule);
    _schedule();
  }

  void _check() {
    if (_sent) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (!rect.overlaps(Offset.zero & MediaQuery.sizeOf(context))) return;
    final a = widget.answer;
    final attempt = int.tryParse('${a['attempt_id']}'),
        question = int.tryParse('${a['question_id']}');
    if (attempt == null || question == null) return;
    _sent = true;
    unawaited(
      (widget.events ?? LearningEventQueue.instance).enqueue(
        'EXPLANATION_VIEWED',
        attemptId: attempt,
        questionId: question,
        questionVersion: a['question_version']?.toString(),
        payload: {
          'phase': 'review',
          'exposure': 'visible_area_not_read_confirmation',
        },
      ),
    );
  }

  @override
  void dispose() {
    _scroll?.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
