import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ads/native_ad_tile.dart';
import '../../core/billing/billing.dart';
import '../../core/monetization/gate_provider.dart';
import '../paywall/locked_sheet.dart';
import '../../core/config/app_config.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../quiz/session.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  static const Map<String, IconData> _icons = {
    'school': Icons.school,
    'air': Icons.air,
    'link': Icons.link,
    'checklist': Icons.checklist,
    'inventory_2': Icons.inventory_2,
    'warning': Icons.warning_amber,
    'oil_barrel': Icons.oil_barrel,
    'alt_route': Icons.alt_route,
    'airline_seat_recline_normal': Icons.airline_seat_recline_normal,
    'directions_bus': Icons.directions_bus,
    'groups': Icons.groups,
    'account_tree': Icons.account_tree,
    'domain': Icons.domain,
    'autorenew': Icons.autorenew,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final allAsync = ref.watch(allQuestionsProvider);
    final total = allAsync.value?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('appName')),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart),
            onPressed: () => context.push('/stats'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            context.tr('homeGreeting'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('homeReadiness'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        total == 0
                            ? '0%'
                            : '${(progress.answeredCount / total * 100).round()}%',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: total == 0 ? 0 : progress.answeredCount / total,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr('homeOfBank', {
                      'done': '${progress.answeredCount}',
                      'total': '$total',
                    }),
                  ),
                  const SizedBox(height: 8),
                  _PassChance(progress: progress, total: total),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 16,
                    children: [
                      Text(
                        context.tr('homeDailyProgress', {
                          'done': '${progress.todayCount}',
                          'goal': '${progress.dailyGoal}',
                        }),
                      ),
                      Text(
                        context.tr(
                          progress.streak == 1 ? 'homeStreakOne' : 'homeStreak',
                          {'n': '${progress.streak}'},
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _RewardedCard(),
          const SizedBox(height: 12),
          _WeakestCard(icons: _icons),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.timer_outlined,
                  label: context.tr('homeQuickExam'),
                  onTap: () => context.push('/exam'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAction(
                  icon: Icons.replay_outlined,
                  label: context.tr('homeQuickMissed'),
                  onTap: () => context.push('/review'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAction(
                  icon: Icons.wb_sunny_outlined,
                  label: context.tr('homeQuickDaily'),
                  onTap: () {
                    final all = allAsync.value ?? const <Question>[];
                    if (all.isEmpty) return;
                    // Same question all day: index from the calendar date.
                    final now = DateTime.now();
                    final day =
                        DateTime(
                          now.year,
                          now.month,
                          now.day,
                        ).millisecondsSinceEpoch ~/
                        86400000;
                    final gate = ref.read(freeTierGateProvider);
                    final open = gate?.unlockedOnly(all) ?? all;
                    if (open.isEmpty) return;
                    final q = open[(day * 7919) % open.length];
                    context.push(
                      '/quiz',
                      extra: QuizConfig(
                        title: context.tr('homeQuickDaily'),
                        questions: [q],
                        mode: QuizMode.practice,
                        categoryId: 'daily',
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            context.tr('homeCategories'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final c in cats) ...[
            _CategoryTile(category: c, icons: _icons),
            const SizedBox(height: 8),
          ],
          const NativeAdTile(),
        ],
      ),
    );
  }
}

/// Weakest-area card: highlights the category with the lowest accuracy
/// (among those with enough answers) and jumps straight into practicing it.
class _WeakestCard extends ConsumerWidget {
  const _WeakestCard({required this.icons});
  final Map<String, IconData> icons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final all = ref.watch(allQuestionsProvider).value ?? const <Question>[];
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final byCat = {for (final q in all) q.id: q.categoryId};
    final weak = weakestCategoryId(progress.attempts, progress.correct, byCat);
    if (weak == null) return const SizedBox.shrink();
    final tallies = categoryTallies(progress.attempts, progress.correct, byCat);
    final t = tallies[weak] ?? (0, 0);
    final pct = t.$1 == 0 ? 0 : (t.$2 / t.$1 * 100).round();
    final cat = cats.where((c) => c.id == weak).firstOrNull;
    final title = cat == null ? weak : context.cat(cat.id, cat.title);
    final questions =
        ref.watch(categoryQuestionsProvider(weak)).value ?? const <Question>[];

    return Card(
      child: ListTile(
        leading: Icon(
          Icons.trending_down,
          color: Theme.of(context).colorScheme.error,
        ),
        title: Text(context.tr('weakestTitle')),
        subtitle: Text(
          '$title  ·  ${context.tr('weakestAccuracy', {'pct': '$pct'})}',
        ),
        trailing: Icon(
          icons[cat?.icon ?? 'school'] ?? Icons.school,
          color: Theme.of(context).colorScheme.primary,
        ),
        onTap: questions.isEmpty
            ? null
            : () {
                ref.read(progressProvider.notifier).setLastCategory(weak);
                context.push(
                  '/quiz',
                  extra: QuizConfig(
                    title: title,
                    questions: List.of(ref.read(freeTierGateProvider)?.unlockedOnly(questions) ?? questions)..shuffle(),
                    mode: QuizMode.practice,
                    categoryId: weak,
                  ),
                );
              },
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Column(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends ConsumerWidget {
  const _CategoryTile({required this.category, required this.icons});
  final QuizCategory category;
  final Map<String, IconData> icons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    final progress = ref.watch(progressProvider);
    final answered = questions
        .where((q) => progress.attempts.containsKey(q.id))
        .length;
    final gate = ref.watch(freeTierGateProvider);
    final pro = ref.watch(billingProvider).pro;
    final free = gate?.unlockedCount(category.id) ?? questions.length;
    final locked = gate?.lockedCount(category.id) ?? 0;
    final empty = questions.isEmpty;
    final allSample = questions.isNotEmpty && questions.every((q) => q.sample);

    return Card(
      child: ListTile(
        leading: Icon(
          icons[category.icon] ?? Icons.school,
          color: empty
              ? Theme.of(context).disabledColor
              : Theme.of(context).colorScheme.primary,
        ),
        title: Row(
          children: [
            Flexible(child: Text(context.cat(category.id, category.title))),
            if (allSample) ...[
              const SizedBox(width: 6),
              Chip(
                label: Text(context.tr('sampleTag')),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ],
        ),
        subtitle: Text(
          empty
              ? context.tr('comingSoon')
              : context.tr('questionsCount', {'n': '${questions.length}'}) +
                    (answered > 0
                        ? '  ·  ${context.tr('doneN', {'n': '$answered'})}'
                        : '') +
                    (!pro && locked > 0
                        ? '\n${context.tr('freeLockedCounts', {'free': '$free', 'locked': '$locked'})}'
                        : ''),
        ),
        trailing: empty
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!pro && locked > 0)
                    IconButton(
                      icon: const Icon(Icons.lock_outline),
                      tooltip: context.tr('lockedCount', {'locked': '$locked'}),
                      onPressed: () => showLockedSheet(context, domainId: category.id),
                    ),
                  _AccuracyBadge(questions: questions, progress: progress),
                ],
              ),
        onTap: empty
            ? () => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('emptyCategoryBody'))),
              )
            : () {
                ref
                    .read(progressProvider.notifier)
                    .setLastCategory(category.id);
                context.push(
                  '/quiz',
                  extra: QuizConfig(
                    title: context.cat(category.id, category.title),
                    questions: List.of(gate?.unlockedOnly(questions) ?? questions)..shuffle(),
                    mode: QuizMode.practice,
                    categoryId: category.id,
                  ),
                );
              },
      ),
    );
  }
}

/// Estimated chance of passing: logistic on accuracy around the 80% pass
/// mark, scaled by how much of the bank was covered. Shown as an estimate.
class _PassChance extends StatelessWidget {
  const _PassChance({required this.progress, required this.total});
  final ProgressData progress;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (progress.answeredCount < 20 || total == 0) {
      return Text(
        context.tr('homePassChanceNeed'),
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    final acc = progress.accuracy;
    final p = 1 / (1 + math.exp(-(acc - AppConfig.passScore) * 12));
    final coverage = math.min(1.0, progress.answeredCount / (total * 0.5));
    final pct = math.min(99, (p * coverage * 100).round());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('homePassChance'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Text('$pct%', style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          context.tr('homePassChanceNote'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Per-category accuracy chip: icon + percent, so colour is never the only
/// signal. Hidden until at least one question was answered.
class _AccuracyBadge extends StatelessWidget {
  const _AccuracyBadge({required this.questions, required this.progress});
  final List<Question> questions;
  final ProgressData progress;

  @override
  Widget build(BuildContext context) {
    var attempts = 0;
    var correct = 0;
    for (final q in questions) {
      attempts += progress.attempts[q.id] ?? 0;
      correct += progress.correct[q.id] ?? 0;
    }
    if (attempts == 0) return const Icon(Icons.chevron_right);
    final pct = (correct / attempts * 100).round();
    final Color color;
    final IconData icon;
    if (pct >= 90) {
      color = AppColors.correct(context);
      icon = Icons.check_circle;
    } else if (pct >= 70) {
      color = AppColors.warning(context);
      icon = Icons.timelapse;
    } else {
      color = AppColors.wrong(context);
      icon = Icons.error_outline;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(
          '$pct%',
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
        const Icon(Icons.chevron_right),
      ],
    );
  }
}


/// Rewarded entry on Home, visible before the free quota ends: watch an
/// ad, unlock 10 more questions in a category (the locked sheet picks).
class _RewardedCard extends ConsumerWidget {
  const _RewardedCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(billingProvider).pro) return const SizedBox.shrink();
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final gate = ref.watch(freeTierGateProvider);
    final lockedCat = cats
        .where((c) => (gate?.lockedCount(c.id) ?? 0) > 0)
        .firstOrNull;
    if (lockedCat == null) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: Icon(
          Icons.ondemand_video_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(
          context.tr('watchAdUnlock', {
            'n': '${AppConfig.rewardedUnlockCount}',
          }),
        ),
        subtitle: Text(
          context.tr('freeLockedCounts', {
            'free': '${gate?.unlockedCount(lockedCat.id) ?? 0}',
            'locked': '${gate?.lockedCount(lockedCat.id) ?? 0}',
          }),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showLockedSheet(context, domainId: lockedCat.id),
      ),
    );
  }
}
