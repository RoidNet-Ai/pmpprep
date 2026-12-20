import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ads/native_ad_tile.dart';
import '../../core/billing/billing.dart';
import '../../core/monetization/gate_provider.dart';
import '../paywall/locked_sheet.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/project_board.dart';
import '../quiz/session.dart';

/// Category list with per-category mode choice (all / unseen / missed).
class PracticePage extends ConsumerWidget {
  const PracticePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.assignment_outlined, color: AppColors.indigo),
            const SizedBox(width: 8),
            Text(
              context.tr('practiceTitle'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SmartModes(),
          const SizedBox(height: 8),
          for (final c in cats) ...[
            _PracticeTile(category: c),
            const SizedBox(height: 8),
          ],
          const NativeAdTile(),
        ],
      ),
    );
  }
}

class _PracticeTile extends ConsumerWidget {
  const _PracticeTile({required this.category});
  final QuizCategory category;

  void _start(
    BuildContext context,
    WidgetRef ref,
    List<Question> pool,
    String suffix,
  ) {
    if (pool.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('emptyCategoryBody'))));
      return;
    }
    ref.read(progressProvider.notifier).setLastCategory(category.id);
    context.push(
      '/quiz',
      extra: QuizConfig(
        title:
            '${context.cat(category.id, context.cat(category.id, category.title))}$suffix',
        questions: List.of(pool)..shuffle(),
        mode: QuizMode.practice,
        categoryId: category.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    final progress = ref.watch(progressProvider);
    if (questions.isEmpty) {
      return TaskCard(
        accent: AppColors.accentFor(category.id),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.cat(category.id, category.title)),
          subtitle: Text(context.tr('comingSoon')),
          enabled: false,
        ),
      );
    }
    final gate = ref.watch(freeTierGateProvider);
    final open = gate?.unlockedOnly(questions) ?? questions;
    final locked = gate?.lockedCount(category.id) ?? 0;
    final pro = ref.watch(billingProvider).pro;
    final unseen = open
        .where((q) => !progress.attempts.containsKey(q.id))
        .toList();
    final missed = open.where((q) => progress.missed.contains(q.id)).toList();
    final answered = questions
        .where((q) => progress.attempts.containsKey(q.id))
        .length;

    return TaskCard(
      accent: AppColors.accentFor(category.id),
      progress: questions.isEmpty ? null : answered / questions.length,
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(context.cat(category.id, category.title)),
        subtitle: Text(
          answered == 0
              ? context.tr('questionsCount', {'n': '${questions.length}'})
              : context.tr('practiceTileSub', {
                  'n': '${questions.length}',
                  'a': '$answered',
                  'm': '${missed.length}',
                }),
        ),
        childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () => _start(context, ref, open, ''),
                child: Text(context.tr('practiceAll')),
              ),
              OutlinedButton(
                onPressed: unseen.isEmpty
                    ? null
                    : () => _start(
                        context,
                        ref,
                        unseen,
                        ' · ${context.tr('suffixNew')}',
                      ),
                child: Text(
                  '${context.tr('practiceUnseen')} (${unseen.length})',
                ),
              ),
              OutlinedButton(
                onPressed: missed.isEmpty
                    ? null
                    : () => _start(
                        context,
                        ref,
                        missed,
                        ' · ${context.tr('suffixMissed')}',
                      ),
                child: Text(
                  '${context.tr('practiceMissed')} (${missed.length})',
                ),
              ),
            ],
          ),
          if (!pro && locked > 0) ...[
            const SizedBox(height: 8),
            Text(
              context.tr('freeLockedCounts', {
                'free': '${open.length}',
                'locked': '$locked',
              }),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.lock_open_outlined),
                  label: Text(context.tr('watchAdUnlock', {'n': '10'})),
                  onPressed: () =>
                      showLockedSheet(context, domainId: category.id),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Cross-category study modes: random, hard, saved, diagnostic.
class _SmartModes extends ConsumerWidget {
  const _SmartModes();

  void _go(
    BuildContext context,
    String title,
    List<Question> pool, {
    QuizMode mode = QuizMode.practice,
    int? timeLimitSec,
    String categoryId = 'mixed',
    bool proOnly = false,
  }) {
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('smartEmpty'))));
      return;
    }
    context.push(
      '/quiz',
      extra: QuizConfig(
        title: title,
        questions: pool,
        mode: mode,
        categoryId: categoryId,
        timeLimitSec: timeLimitSec,
        proOnly: proOnly,
      ),
    );
  }

  List<Question> _take(List<Question> pool, int n) {
    final copy = List<Question>.of(pool)..shuffle();
    return copy.take(n).toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bank = ref.watch(allQuestionsProvider).value ?? const <Question>[];
    final gate = ref.watch(freeTierGateProvider);
    final all = gate?.unlockedOnly(bank) ?? bank;
    final progress = ref.watch(progressProvider);

    List<Question> hard() {
      final scored = <Question>[
        for (final q in all)
          if ((progress.attempts[q.id] ?? 0) > 0 &&
              (progress.correct[q.id] ?? 0) / progress.attempts[q.id]! < 0.7)
            q,
      ];
      scored.sort((a, b) {
        final ra = (progress.correct[a.id] ?? 0) / progress.attempts[a.id]!;
        final rb = (progress.correct[b.id] ?? 0) / progress.attempts[b.id]!;
        return ra.compareTo(rb);
      });
      return scored.take(20).toList()..shuffle();
    }

    // Challenge: 20 timed questions from the user's weak spots (missed or
    // under 70% accuracy), padded with unseen questions.
    List<Question> challenge() {
      final weak = <Question>[
        for (final q in all)
          if (progress.missed.contains(q.id) ||
              ((progress.attempts[q.id] ?? 0) > 0 &&
                  (progress.correct[q.id] ?? 0) / progress.attempts[q.id]! <
                      0.7))
            q,
      ]..shuffle();
      final out = weak.take(20).toList();
      if (out.length < 20) {
        final unseen = [
          for (final q in all)
            if ((progress.attempts[q.id] ?? 0) == 0) q,
        ]..shuffle();
        out.addAll(unseen.take(20 - out.length));
      }
      return out..shuffle();
    }

    final badge =
        progress.exams
            .where(
              (e) =>
                  e.categoryId == 'challenge' &&
                  e.total > 0 &&
                  e.correct / e.total >= 0.9,
            )
            .length >=
        2;

    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) {
      return TaskCard(
        accent: AppColors.violet,
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: AppColors.violet, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(sub, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('smartModes'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        tile(
          Icons.shuffle,
          context.tr('smartRandom'),
          context.tr('smartRandomSub'),
          () => _go(context, context.tr('smartRandom'), _take(all, 20)),
        ),
        const SizedBox(height: 8),
        tile(
          Icons.whatshot_outlined,
          context.tr('smartHard'),
          context.tr('smartHardSub'),
          () => _go(context, context.tr('smartHard'), hard(), proOnly: true),
        ),
        const SizedBox(height: 8),
        tile(
          Icons.bookmark_outline,
          context.tr('smartSaved'),
          context.tr('smartSavedSub'),
          () => _go(
            context,
            context.tr('smartSaved'),
            (all.where((q) => progress.bookmarks.contains(q.id)).toList()
              ..shuffle()),
          ),
        ),
        const SizedBox(height: 8),
        tile(
          badge ? Icons.military_tech : Icons.bolt_outlined,
          context.tr('smartChallenge'),
          context.tr(badge ? 'smartChallengeBadge' : 'smartChallengeSub'),
          () => _go(
            context,
            context.tr('smartChallenge'),
            challenge(),
            mode: QuizMode.exam,
            categoryId: 'challenge',
            proOnly: true,
            timeLimitSec: 20 * AppConfig.examTimePerQuestionSec,
          ),
        ),
        const SizedBox(height: 8),
        tile(
          Icons.fact_check_outlined,
          context.tr('smartDiagnostic'),
          context.tr('smartDiagnosticSub'),
          () => _go(
            context,
            context.tr('smartDiagnostic'),
            _take(all, 30),
            mode: QuizMode.exam,
            proOnly: true,
            timeLimitSec: 30 * AppConfig.examTimePerQuestionSec,
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
