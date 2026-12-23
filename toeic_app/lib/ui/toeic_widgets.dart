import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'toeic_theme.dart';

class StudyAuthFrame extends StatelessWidget {
  final Widget child;
  const StudyAuthFrame({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ToeicColors.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Card(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class StudyScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  const StudyScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final navigation = bottomNavigationBar;
      if (constraints.maxWidth < 1000 || navigation is! StudyNavigation) {
        return Scaffold(
          appBar: appBar,
          body: body,
          bottomNavigationBar: bottomNavigationBar,
        );
      }
      const labels = ['Trang chủ', 'Luyện đề', 'Từ vựng', 'Hồ sơ'];
      const icons = [
        Icons.grid_view_outlined,
        Icons.article_outlined,
        Icons.menu_book_outlined,
        Icons.person_outline,
      ];
      return Material(
        color: ToeicColors.background,
        child: Row(
          children: [
            Container(
              width: 210,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(right: BorderSide(color: ToeicColors.line)),
              ),
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: StudyBrand(),
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    for (var i = 0; i < labels.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        child: Material(
                          color: navigation.selected == i
                              ? ToeicColors.mint
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                          child: ListTile(
                            dense: true,
                            selected: navigation.selected == i,
                            selectedColor: ToeicColors.teal,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            leading: Icon(icons[i], size: 18),
                            title: Text(labels[i]),
                            onTap: () => navigation.navigate(i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Scaffold(appBar: appBar, body: body),
            ),
          ],
        ),
      );
    },
  );
}

class StudyAdaptiveGrid extends StatelessWidget {
  final List<Widget> children;
  const StudyAdaptiveGrid({super.key, required this.children});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 700 ? 2 : 1;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class StudyNavigation extends StatelessWidget {
  final int selected;
  const StudyNavigation({super.key, required this.selected});
  void navigate(int index) {
    if (index != selected) {
      Get.offNamed(['/home', '/test', '/vocabulary', '/profile'][index]);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: ToeicColors.line)),
    ),
    child: NavigationBar(
      selectedIndex: selected,
      onDestinationSelected: navigate,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined, size: 20),
          selectedIcon: Icon(Icons.grid_view_rounded, size: 20),
          label: 'Trang chủ',
        ),
        NavigationDestination(
          icon: Icon(Icons.article_outlined, size: 20),
          selectedIcon: Icon(Icons.article_rounded, size: 20),
          label: 'Luyện đề',
        ),
        NavigationDestination(
          icon: Icon(Icons.menu_book_outlined, size: 20),
          selectedIcon: Icon(Icons.menu_book_rounded, size: 20),
          label: 'Từ vựng',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline, size: 20),
          selectedIcon: Icon(Icons.person, size: 20),
          label: 'Hồ sơ',
        ),
      ],
    ),
  );
}

class StudyPage extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double maxWidth;
  const StudyPage({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.maxWidth = 1040,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding:
              constraints.maxWidth < 600 && padding == const EdgeInsets.all(20)
              ? const EdgeInsets.all(14)
              : padding,
          child: child,
        ),
      ),
    ),
  );
}

class StudyHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  const StudyHeading({super.key, required this.title, this.subtitle = ''});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.headlineMedium),
      if (subtitle.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(color: ToeicColors.muted, fontSize: 13),
        ),
      ],
    ],
  );
}

class StudyTag extends StatelessWidget {
  final String text;
  final Color color, background;
  const StudyTag(
    this.text, {
    super.key,
    this.color = ToeicColors.teal,
    this.background = ToeicColors.mint,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
    ),
  );
}

class StudyEmpty extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final VoidCallback? onRetry;
  const StudyEmpty({
    super.key,
    required this.title,
    this.message = '',
    this.icon = Icons.inbox_outlined,
    this.onRetry,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (message.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: ToeicColors.muted, fontSize: 13),
          ),
        ],
        if (onRetry != null) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Tải lại'),
          ),
        ],
      ],
    ),
  );
}

class StudyMetric extends StatelessWidget {
  final String value, label;
  final IconData? icon;
  const StudyMetric({
    super.key,
    required this.value,
    required this.label,
    this.icon,
  });
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
        ],
      ),
    ),
  );
}

class StudyBrand extends StatelessWidget {
  final bool light;
  const StudyBrand({super.key, this.light = false});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: light ? Colors.white.withValues(alpha: .15) : ToeicColors.teal,
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text(
          'T',
          style: TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        'TOEIC',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: light ? Colors.white : ToeicColors.ink,
        ),
      ),
    ],
  );
}

int studyInt(dynamic value) => int.tryParse(value?.toString() ?? '') ?? 0;

bool studyShowsQuestionImage(Map<String, dynamic> question) {
  final part = studyInt(question['part_number']);
  if (part != 3 && part != 4) return true;
  return RegExp(
    r'\blook\s+at\s+the\s+graphic\b',
    caseSensitive: false,
  ).hasMatch(question['question_text']?.toString() ?? '');
}

String studyDate(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return 'Chưa hoàn tất';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}
