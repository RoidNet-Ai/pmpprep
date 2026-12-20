import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/debug/shot_mode.dart';
import '../../core/ads/native_ad_tile.dart';
import '../../core/billing/billing.dart';
import '../../core/config/app_config.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/monetization/gate_provider.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/project_board.dart';
import '../paywall/locked_sheet.dart';
import '../quiz/session.dart';

/// The home screen is a project board, not a question menu: a dark
/// indigo Gantt panel (one bar per work package, amber today line,
/// milestone diamond for exam day), a kanban strip (To do / Doing /
/// Done), then the work packages as task cards with a side stripe and
/// a mini timeline. That structure is this app's identity.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  static const Map<String, IconData> _icons = {
    'groups': Icons.groups,
    'account_tree': Icons.account_tree,
    'domain': Icons.domain,
    'autorenew': Icons.autorenew,
    'school': Icons.school,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final all = ref.watch(allQuestionsProvider).value ?? const <Question>[];
    final gate = ref.watch(freeTierGateProvider);
    final pro = ref.watch(billingProvider).pro;

    final answeredByCat = <String, int>{};
    final totalByCat = <String, int>{};
    for (final q in all) {
      totalByCat[q.categoryId] = (totalByCat[q.categoryId] ?? 0) + 1;
      if (progress.attempts.containsKey(q.id)) {
        answeredByCat[q.categoryId] = (answeredByCat[q.categoryId] ?? 0) + 1;
      }
    }
    final freeOpen = pro
        ? all.length
        : cats.fold(0, (sum, c) => sum + (gate?.unlockedCount(c.id) ?? 0));
    final locked = pro
        ? 0
        : cats.fold(0, (sum, c) => sum + (gate?.lockedCount(c.id) ?? 0));
    final readiness =
        all.isEmpty ? 0 : (progress.answeredCount / all.length * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.view_kanban, color: AppColors.indigo),
            const SizedBox(width: 8),
            Text(
              context.tr('appName'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          Text(
            context.tr('homeGreeting'),
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          _BoardPanel(
            cats: cats,
            answeredByCat: answeredByCat,
            totalByCat: totalByCat,
            readiness: readiness,
            progress: progress,
            total: all.length,
          ),
          const SizedBox(height: 16),
          // Kanban strip: the same numbers a board would show.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KanbanColumn(
                  title: context.tr('boardTodo'),
                  count: math.max(0, freeOpen - progress.answeredCount),
                  color: AppColors.indigo,
                  lines: [
                    context.tr('boardFreeOpen', {'n': '$freeOpen'}),
                    if (!pro && locked > 0)
                      context.tr('boardLockedN', {'n': '$locked'}),
                  ],
                ),
                const SizedBox(width: 10),
                KanbanColumn(
                  title: context.tr('boardDoing'),
                  count: progress.todayCount,
                  color: AppColors.violet,
                  lines: [
                    context.tr('homeDailyProgress', {
                      'done': '${progress.todayCount}',
                      'goal': '${progress.dailyGoal}',
                    }),
                    context.tr(
                      progress.streak == 1 ? 'homeStreakOne' : 'homeStreak',
                      {'n': '${progress.streak}'},
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                KanbanColumn(
                  title: context.tr('boardDone'),
                  count: progress.answeredCount,
                  color: AppColors.amberDeep,
                  lines: [
                    context.tr(
                      'boardAnswered',
                      {'n': '${progress.answeredCount}'},
                    ),
                    context.tr('homeOfBank', {
                      'done': '${progress.answeredCount}',
                      'total': '${all.length}',
                    }),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _RewardedCard(),
          const _WeakestCard(),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _QuickAction(
                  icon: Icons.timer_outlined,
                  label: context.tr('homeQuickExam'),
                  accent: AppColors.violet,
                  onTap: () => context.push('/exam'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAction(
                  icon: Icons.fact_check_outlined,
                  label: context.tr('homeQuickMissed'),
                  accent: AppColors.amberDeep,
                  onTap: () => context.push('/review'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAction(
                  icon: Icons.flag_outlined,
                  label: context.tr('homeQuickDaily'),
                  accent: AppColors.indigo,
                  onTap: () {
                    if (all.isEmpty) return;
                    // Same question all day: index from the calendar date.
                    final now = DateTime.now();
                    final day = DateTime(now.year, now.month, now.day)
                            .millisecondsSinceEpoch ~/
                        86400000;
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
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Icon(Icons.assignment_outlined, color: AppColors.indigo),
              const SizedBox(width: 8),
              Text(
                context.tr('homeCategories'),
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final c in cats) ...[
            _CategoryTile(category: c, icons: _icons),
            const SizedBox(height: 10),
          ],
          const NativeAdTile(),
        ],
      ),
    );
  }
}

/// Dark indigo board panel: the study plan as a Gantt chart. One bar
/// per work package, staggered like a real schedule, amber today line
/// at the readiness point, milestone diamond = exam day.
class _BoardPanel extends StatelessWidget {
  const _BoardPanel({
    required this.cats,
    required this.answeredByCat,
    required this.totalByCat,
    required this.readiness,
    required this.progress,
    required this.total,
  });
  final List<QuizCategory> cats;
  final Map<String, int> answeredByCat;
  final Map<String, int> totalByCat;
  final int readiness;
  final ProgressData progress;
  final int total;

  @override
  Widget build(BuildContext context) {
    final rows = <GanttRow>[
      for (var i = 0; i < cats.length; i++)
        GanttRow(
          start: i * 0.14,
          end: math.min(0.97, 0.55 + i * 0.14),
          progress: (totalByCat[cats[i].id] ?? 0) == 0
              ? 0
              : (answeredByCat[cats[i].id] ?? 0) /
                  (totalByCat[cats[i].id] ?? 1),
          color: AppColors.accentFor(cats[i].id) == AppColors.amberDeep
              ? AppColors.amber
              : Color.lerp(
                  AppColors.accentFor(cats[i].id),
                  Colors.white,
                  0.25,
                )!,
        ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.indigoDeep, AppColors.indigo, AppColors.violet],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('boardTimeline'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                context.tr('homeReadiness'),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$readiness%',
                style: const TextStyle(
                  color: AppColors.amber,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < cats.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: rows[i].color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    context.cat(cats[i].id, cats[i].title),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${answeredByCat[cats[i].id] ?? 0}/${totalByCat[cats[i].id] ?? 0}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          GanttChart(
            rows: rows,
            today: total == 0
                ? 0.04
                : (0.04 + 0.9 * progress.answeredCount / total)
                    .clamp(0.04, 0.96),
            height: 118,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(width: 14, height: 3, color: AppColors.amber),
              const SizedBox(width: 6),
              Text(
                context.tr('boardToday'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              const Icon(Icons.diamond, size: 16, color: AppColors.amber),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  context.tr('boardMilestone'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _PassChance(progress: progress, total: total),
        ],
      ),
    );
  }
}

/// Weakest work package, flagged like a task at risk on the board.
class _WeakestCard extends ConsumerWidget {
  const _WeakestCard();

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

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TaskCard(
        accent: Theme.of(context).colorScheme.error,
        onTap: questions.isEmpty
            ? null
            : () {
                ref.read(progressProvider.notifier).setLastCategory(weak);
                context.push(
                  '/quiz',
                  extra: QuizConfig(
                    title: title,
                    questions: List.of(
                      ref.read(freeTierGateProvider)?.unlockedOnly(questions) ??
                          questions,
                    )..shuffle(),
                    mode: QuizMode.practice,
                    categoryId: weak,
                  ),
                );
              },
        child: Row(
          children: [
            Icon(
              Icons.warning_amber,
              color: Theme.of(context).colorScheme.error,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('weakestTitle'),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '$title  ·  ${context.tr('weakestAccuracy', {'pct': '$pct'})}',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TaskCard(
      accent: accent,
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: accent, size: 28),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// One work package as a kanban task card: side stripe in the package
/// colour, status chips (open/locked), mini Gantt bar of progress.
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
    final accent = AppColors.accentFor(category.id);

    return TaskCard(
      accent: accent,
      progress: empty ? null : answered / questions.length,
      onTap: empty
          ? () => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('emptyCategoryBody'))),
              )
          : () {
              ref.read(progressProvider.notifier).setLastCategory(category.id);
              context.push(
                '/quiz',
                extra: QuizConfig(
                  title: context.cat(category.id, category.title),
                  questions:
                      List.of(gate?.unlockedOnly(questions) ?? questions)
                        ..shuffle(),
                  mode: QuizMode.practice,
                  categoryId: category.id,
                ),
              );
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icons[category.icon] ?? Icons.assignment_outlined,
                  color: accent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.cat(category.id, category.title),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              _AccuracyBadge(questions: questions, progress: progress),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            empty
                ? context.tr('comingSoon')
                : context.tr('questionsCount', {'n': '${questions.length}'}) +
                    (answered > 0
                        ? '  ·  ${context.tr('doneN', {'n': '$answered'})}'
                        : ''),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (!empty && !pro && locked > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusChip(
                  label: '${context.tr('taskOpen')}: $free',
                  color: AppColors.indigo,
                  icon: Icons.lock_open,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showLockedSheet(context, domainId: category.id),
                  child: StatusChip(
                    label: '${context.tr('taskLocked')}: $locked',
                    color: AppColors.amberDeep,
                    icon: Icons.lock_outline,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Estimated chance of passing: logistic on accuracy around the pass
/// mark, scaled by coverage. Shown as an estimate, on the board panel.
class _PassChance extends StatelessWidget {
  const _PassChance({required this.progress, required this.total});
  final ProgressData progress;
  final int total;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: Colors.white.withValues(alpha: 0.9));
    if (progress.answeredCount < 20 || total == 0) {
      return Text(context.tr('homePassChanceNeed'), style: style);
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
                style: style.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              '$pct%',
              style: const TextStyle(
                color: AppColors.amber,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        Text(context.tr('homePassChanceNote'), style: style),
      ],
    );
  }
}

/// Per-package accuracy chip: icon + percent, so colour is never the
/// only signal. Hidden until at least one question was answered.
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

/// Rewarded entry on the board, visible before the free quota ends:
/// watch an ad, unlock 10 more questions in a work package.
class _RewardedCard extends ConsumerWidget {
  const _RewardedCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A screenshot run draws no rewarded-ad promo. It is an invitation to watch
    // an ad, and a store frame that advertises ads - or shows one sliced by the
    // fold - is not the picture the listing wants.
    if (debugShotActive) return const SizedBox.shrink();
    if (ref.watch(billingProvider).pro) return const SizedBox.shrink();
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final gate = ref.watch(freeTierGateProvider);
    final lockedCat =
        cats.where((c) => (gate?.lockedCount(c.id) ?? 0) > 0).firstOrNull;
    if (lockedCat == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TaskCard(
        accent: AppColors.amber,
        onTap: () => showLockedSheet(context, domainId: lockedCat.id),
        child: Row(
          children: [
            const Icon(
              Icons.ondemand_video_outlined,
              color: AppColors.amberDeep,
              size: 30,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('watchAdUnlock', {
                      'n': '${AppConfig.rewardedUnlockCount}',
                    }),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    context.tr('freeLockedCounts', {
                      'free': '${gate?.unlockedCount(lockedCat.id) ?? 0}',
                      'locked': '${gate?.lockedCount(lockedCat.id) ?? 0}',
                    }),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}
