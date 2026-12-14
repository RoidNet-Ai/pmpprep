import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../quiz/session.dart';

/// Exam simulator: timed sessions with no feedback until the end.
class ExamPage extends ConsumerWidget {
  const ExamPage({super.key});

  List<Question> _pick(List<Question> pool, int n) {
    final copy = List<Question>.of(pool)..shuffle();
    return copy.take(n).toList();
  }

  int _timeFor(int n) => n * AppConfig.examTimePerQuestionSec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final allAsync = ref.watch(allQuestionsProvider);
    final all = allAsync.value ?? const <Question>[];

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('examTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            context.tr('examSubtitle', {
              'pct': '${(AppConfig.passScore * 100).round()}',
            }),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          if (all.isNotEmpty)
            _ExamTile(
              title: context.tr('examAllMixed'),
              count: all.length < 50 ? all.length : 50,
              timeSec: _timeFor(all.length < 50 ? all.length : 50),
              icon: Icons.shuffle,
              onTap: () {
                final n = all.length < 50 ? all.length : 50;
                context.push(
                  '/quiz',
                  extra: QuizConfig(
                    title: context.tr('examAllMixed'),
                    questions: _pick(all, n),
                    mode: QuizMode.exam,
                    categoryId: 'mixed',
                    timeLimitSec: _timeFor(n),
                  ),
                );
              },
            ),
          for (final c in cats)
            _CategoryExamTile(category: c, pick: _pick, timeFor: _timeFor),
        ],
      ),
    );
  }
}

class _CategoryExamTile extends ConsumerWidget {
  const _CategoryExamTile({
    required this.category,
    required this.pick,
    required this.timeFor,
  });
  final QuizCategory category;
  final List<Question> Function(List<Question>, int) pick;
  final int Function(int) timeFor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    if (questions.isEmpty) return const SizedBox.shrink();
    final n = questions.length < 20 ? questions.length : 20;
    return _ExamTile(
      title: context.cat(category.id, category.title),
      count: n,
      timeSec: timeFor(n),
      icon: Icons.assignment_outlined,
      onTap: () => context.push(
        '/quiz',
        extra: QuizConfig(
          title:
              '${context.cat(category.id, context.cat(category.id, category.title))} ${context.tr('examSuffix')}',
          questions: pick(questions, n),
          mode: QuizMode.exam,
          categoryId: category.id,
          timeLimitSec: timeFor(n),
        ),
      ),
    );
  }
}

class _ExamTile extends StatelessWidget {
  const _ExamTile({
    required this.title,
    required this.count,
    required this.timeSec,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final int count;
  final int timeSec;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final countStr = context.tr('examQuestions', {'n': '$count'});
    final minStr = context.tr('examMinutes', {
      'n': '${(timeSec / 60).round()}',
    });
    return Card(
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text('$countStr  ·  $minStr'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
