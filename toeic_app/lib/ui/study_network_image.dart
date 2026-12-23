import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Browser image elements avoid depending on the CanvasKit image fetch path.
class StudyNetworkImage extends StatefulWidget {
  final String url;
  final double? width;
  final BoxFit fit;
  const StudyNetworkImage({
    super.key,
    required this.url,
    this.width = double.infinity,
    this.fit = BoxFit.contain,
  });

  @override
  State<StudyNetworkImage> createState() => _StudyNetworkImageState();
}

class _StudyNetworkImageState extends State<StudyNetworkImage> {
  int retry = 0;
  Future<void> _retry() async {
    await NetworkImage(
      widget.url,
      webHtmlElementStrategy: kIsWeb
          ? WebHtmlElementStrategy.prefer
          : WebHtmlElementStrategy.never,
    ).evict();
    if (mounted) setState(() => retry++);
  }

  @override
  Widget build(BuildContext context) => Image.network(
    widget.url,
    key: ValueKey('${widget.url}:$retry'),
    width: widget.width,
    fit: widget.fit,
    webHtmlElementStrategy: kIsWeb
        ? WebHtmlElementStrategy.prefer
        : WebHtmlElementStrategy.never,
    errorBuilder: (context, error, stack) {
      debugPrint('Image failed: ${widget.url}: $error');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Không tải được ảnh của câu hỏi.'),
          TextButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Thử lại ảnh'),
          ),
        ],
      );
    },
  );
}

/// Ảnh câu hỏi có chiều cao giới hạn; chạm để phóng to toàn màn hình.
class ZoomableStudyImage extends StatelessWidget {
  final String url;
  final double maxHeight;
  const ZoomableStudyImage({
    super.key,
    required this.url,
    this.maxHeight = 240,
  });

  void _open(BuildContext context) => showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(child: StudyNetworkImage(url: url)),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Colors.white24),
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => _open(context),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        color: const Color(0xFFF1F5F9),
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Stack(
          alignment: Alignment.center,
          children: [
            StudyNetworkImage(url: url, width: null),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.zoom_out_map,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
