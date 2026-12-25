import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/monetization/gate_provider.dart';
import '../../core/state/app_state.dart';
import '../quiz/session.dart';

/// Missed-question queue (spaced repetition lite) and bookmarks.
class ReviewPage extends ConsumerWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final bank = ref.watch(allQuestionsProvider).value ?? const <Question>[];
    final gate = ref.watch(freeTierGateProvider);
    final all = gate?.unlockedOnly(bank) ?? bank;
    final missed = all.where((q) => progress.missed.contains(q.id)).toList();
    final bookmarked = all
        .where((q) => progress.bookmarks.contains(q.id))
        .toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('tabReview')),
          bottom: TabBar(
            tabs: [
              Tab(text: '${context.tr('reviewMissed')} (${missed.length})'),
              Tab(
                text: '${context.tr('reviewBookmarks')} (${bookmarked.length})',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _QuestionList(
              questions: missed,
              emptyText: context.tr('reviewEmptyMissed'),
              footnote: context.tr('reviewCleared'),
            ),
            _QuestionList(
              questions: bookmarked,
              emptyText: context.tr('reviewEmptyBookmarks'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionList extends ConsumerWidget {
  const _QuestionList({
    required this.questions,
    required this.emptyText,
    this.footnote,
  });
  final List<Question> questions;
  final String emptyText;
  final String? footnote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (questions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(emptyText, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: Text(context.tr('practiceStart')),
          onPressed: () => context.push(
            '/quiz',
            extra: QuizConfig(
              title: context.tr('tabReview'),
              questions: List.of(questions)..shuffle(),
              mode: QuizMode.practice,
              categoryId: 'review',
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final q in questions)
          Card(
            child: ListTile(
              title: Text(
                q.question,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  q.source,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.bookmark_remove_outlined),
                onPressed: () =>
                    ref.read(progressProvider.notifier).toggleBookmark(q.id),
              ),
            ),
          ),
        if (footnote != null) ...[
          const SizedBox(height: 12),
          Text(
            footnote!,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
