import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/question_repository.dart';
import '../../core/l10n/dates.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';

class StatsPage extends ConsumerWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final all = ref.watch(allQuestionsProvider).value ?? const <Question>[];

    String catTitle(String id) {
      for (final c in cats) {
        if (c.id == id) return context.cat(c.id, c.title);
      }
      return id;
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('statsTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: context.tr('statsAnswered'),
                  value: '${progress.answeredCount}/${all.length}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: context.tr('statsAccuracy'),
                  value: progress.answeredCount == 0
                      ? '-'
                      : '${(progress.accuracyOverAnswered * 100).round()}%',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('statsByCategory'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final c in cats)
            _CategoryStatTile(category: c, progress: progress),
          const SizedBox(height: 16),
          Text(
            context.tr('statsExams'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (progress.exams.isEmpty) Text(context.tr('statsNoExams')),
          for (final e in progress.exams.reversed.take(20))
            Card(
              child: ListTile(
                leading: Icon(
                  e.passed ? Icons.check_circle : Icons.cancel,
                  color: e.passed
                      ? AppColors.correct(context)
                      : AppColors.wrong(context),
                ),
                title: Text(
                  e.categoryId == 'mixed'
                      ? context.tr('examAllMixed')
                      : e.categoryId == 'challenge'
                      ? context.tr('smartChallenge')
                      : catTitle(e.categoryId),
                ),
                subtitle: Text(
                  readableIsoDate(
                    e.dateIso,
                    Localizations.localeOf(context).languageCode,
                  ),
                ),
                trailing: Text(
                  '${e.correct}/${e.total}  ·  ${context.tr(e.passed ? 'statsPassed' : 'statsFailed')}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}

class _CategoryStatTile extends ConsumerWidget {
  const _CategoryStatTile({required this.category, required this.progress});
  final QuizCategory category;
  final ProgressData progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    if (questions.isEmpty) return const SizedBox.shrink();
    var attempts = 0;
    var correct = 0;
    for (final q in questions) {
      attempts += progress.attempts[q.id] ?? 0;
      correct += progress.correct[q.id] ?? 0;
    }
    final acc = attempts == 0 ? 0.0 : correct / attempts;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(context.cat(category.id, category.title))),
                Text(attempts == 0 ? '-' : '${(acc * 100).round()}%'),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: acc,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
          ],
        ),
      ),
    );
  }
}
