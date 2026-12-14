import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';

/// Short "What's new" notes for the current release, kept in the string
/// table so every locale ships its own wording.
class WhatsNewPage extends ConsumerWidget {
  const WhatsNewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('whatsNewTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(
            Icons.new_releases_outlined,
            size: 48,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('whatsNewBody'),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

/// One short study guide per question category. Guides live in the string
/// table (`guide_<id>_title` / `guide_<id>_body`) so every locale
/// carries its own translation.
class StudyGuidesPage extends ConsumerWidget {
  const StudyGuidesPage({super.key});

  static const _categories = ['people', 'process', 'business', 'agile'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('guidesTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              context.tr('guidesSub'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 8),
          for (final cat in _categories)
            Card(
              child: ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(context.tr('guide_${cat}_title')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _GuideDetailPage(category: cat),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GuideDetailPage extends ConsumerWidget {
  const _GuideDetailPage({required this.category});

  final String category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('guide_${category}_title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            context.tr('guide_${category}_body'),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}
