import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/monetization/gate_provider.dart';
import '../quiz/session.dart';

/// Exam simulator: timed sessions with no feedback until the end.
/// Every paper is drawn from the unlocked pool only, so the free tier
/// sits real mocks from its free questions and Pro from the whole bank.
class ExamPage extends ConsumerWidget {
  const ExamPage({super.key});

  List<Question> _pick(List<Question> pool, int n) {
    final copy = List<Question>.of(pool)..shuffle();
    return copy.take(n).toList();
  }

  /// The full 180-question paper, weighted like the July 2026 outline:
  /// People 33%, Process 41% (Agile & Hybrid ride inside it), Business
  /// Environment 26%. Falls back to whatever the pool holds.
  List<Question> _fullMock(List<Question> open) {
    List<Question> of(String id) =>
        open.where((q) => q.categoryId == id).toList();
    final total = AppConfig.fullMockQuestionCount;
    final people = _pick(of('people'), (total * 0.33).round());
    final business = _pick(of('business'), (total * 0.26).round());
    final processShare = total - people.length - business.length;
    final agile = _pick(of('agile'), (processShare * 0.33).round());
    final process = _pick(of('process'), processShare - agile.length);
    final paper = [...people, ...process, ...agile, ...business]..shuffle();
    if (paper.length < total) {
      final used = paper.map((q) => q.id).toSet();
      paper.addAll(
        _pick(
          open.where((q) => !used.contains(q.id)).toList(),
          total - paper.length,
        ),
      );
    }
    return paper;
  }

  int _timeFor(int n) => n * AppConfig.examTimePerQuestionSec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final bank = ref.watch(allQuestionsProvider).value ?? const <Question>[];
    final gate = ref.watch(freeTierGateProvider);
    final all = gate?.unlockedOnly(bank) ?? bank;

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
          if (all.isNotEmpty) ...[
            _ExamTile(
              title: context.tr('examFullMock'),
              subtitle: context.tr('examFullMockNote'),
              count: AppConfig.fullMockQuestionCount,
              timeSec: AppConfig.fullMockDurationSec,
              icon: Icons.assignment_turned_in_outlined,
              onTap: () => context.push(
                '/quiz',
                extra: QuizConfig(
                  title: context.tr('examFullMock'),
                  questions: _fullMock(all),
                  mode: QuizMode.exam,
                  categoryId: 'fullmock',
                  timeLimitSec:
                      AppConfig.debugExamClockSec ??
                      AppConfig.fullMockDurationSec,
                ),
              ),
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 8),
          ],
          for (final c in cats) ...[
            _CategoryExamTile(category: c, pick: _pick, timeFor: _timeFor),
            const SizedBox(height: 8),
          ],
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
    final bank =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    final gate = ref.watch(freeTierGateProvider);
    final questions = gate?.unlockedOnly(bank) ?? bank;
    if (questions.isEmpty) return const SizedBox.shrink();
    final n = questions.length < 20 ? questions.length : 20;
    return _ExamTile(
      title:
          '${context.cat(category.id, category.title)} ${context.tr('examSuffix')}',
      count: n,
      timeSec: timeFor(n),
      icon: Icons.assignment_outlined,
      onTap: () => context.push(
        '/quiz',
        extra: QuizConfig(
          title:
              '${context.cat(category.id, category.title)} ${context.tr('examSuffix')}',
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
    this.subtitle,
    required this.count,
    required this.timeSec,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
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
        subtitle: Text(
          subtitle == null
              ? '$countStr  ·  $minStr'
              : '$subtitle\n$countStr  ·  $minStr',
        ),
        isThreeLine: subtitle != null,
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
