import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ads/fullscreen_ads.dart';
import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/l10n/explanation_text.dart';
import '../../core/theme/app_theme.dart';
import '../paywall/paywall_page.dart';
import 'session.dart';

class ResultsPage extends ConsumerWidget {
  const ResultsPage({super.key, required this.outcome});
  final QuizOutcome outcome;

  String _fmt(int sec) => '${sec ~/ 60}m ${sec % 60}s';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = outcome.config.questions.length;
    final correct = outcome.correctCount;
    final pct = total == 0 ? 0 : (correct / total * 100).round();
    final passed = correct >= (total * AppConfig.passScore).ceil();
    final isExam = outcome.config.mode == QuizMode.exam;

    return Scaffold(
      appBar: AppBar(
        title: Text(outcome.config.title),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const FirstResultPaywallTrigger(),
          const _InterstitialOnResults(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    passed ? Icons.emoji_events : Icons.refresh,
                    size: 56,
                    color: passed
                        ? AppColors.correct(context)
                        : AppColors.warning(context),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isExam
                        ? context.tr(passed ? 'resultsPassed' : 'resultsFailed')
                        : context.tr('resultsScore', {
                            'correct': '$correct',
                            'total': '$total',
                          }),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${context.tr('resultsPct', {'pct': '$pct'})}  ·  ${context.tr('resultsScore', {'correct': '$correct', 'total': '$total'})}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr('resultsTime', {
                      'time': _fmt(outcome.secondsUsed),
                    }),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: total == 0 ? 0 : correct / total,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(5),
                    color: passed
                        ? AppColors.correct(context)
                        : AppColors.wrong(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (outcome.missedIndexes.isNotEmpty) ...[
            Text(
              context.tr('resultsReview'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final i in outcome.missedIndexes)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        outcome.config.questions[i].question,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                          children: [
                            Icon(Icons.close, size: 18, color: AppColors.wrong(context)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(outcome.config.questions[i].choices[outcome.answers[i] ?? 0], style: TextStyle(color: AppColors.wrong(context))),
                            ),
                          ],
                        ),
                      Row(
                          children: [
                            Icon(Icons.check, size: 18, color: AppColors.correct(context)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(outcome.config.questions[i].choices[outcome.config.questions[i].answerIndex], style: TextStyle(color: AppColors.correct(context))),
                            ),
                          ],
                        ),
                      const SizedBox(height: 6),
                      ExplanationText(
                        outcome.config.questions[i],
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (outcome.config.questions[i].why.length ==
                          outcome.config.questions[i].choices.length)
                        for (var j = 0;
                            j < outcome.config.questions[i].choices.length;
                            j++)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                j == outcome.config.questions[i].answerIndex
                                    ? Icons.check
                                    : Icons.close,
                                size: 16,
                                color: j ==
                                        outcome.config.questions[i].answerIndex
                                    ? AppColors.correct(context)
                                    : AppColors.wrong(context),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${String.fromCharCode(65 + j)}. '
                                  '${outcome.config.questions[i].why[j]}',
                                  textDirection: TextDirection.ltr,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                      const SizedBox(height: 6),
                      Text(
                        '${context.tr('sourceLabel')}: ${outcome.config.questions[i].source}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.replay),
              label: Text(context.tr('resultsRetryMissed')),
              onPressed: () {
                final missed = [
                  for (final i in outcome.missedIndexes)
                    outcome.config.questions[i],
                ];
                context.pushReplacement(
                  '/quiz',
                  extra: QuizConfig(
                    title: outcome.config.title,
                    questions: missed..shuffle(),
                    mode: QuizMode.practice,
                    categoryId: outcome.config.categoryId,
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.go('/home'),
            child: Text(context.tr('resultsBackHome')),
          ),
        ],
      ),
    );
  }
}


/// Interstitial at the natural break after a finished session. The
/// fullscreen manager enforces its own spacing and never shows to Pro.
class _InterstitialOnResults extends ConsumerStatefulWidget {
  const _InterstitialOnResults();
  @override
  ConsumerState<_InterstitialOnResults> createState() =>
      _InterstitialOnResultsState();
}

class _InterstitialOnResultsState
    extends ConsumerState<_InterstitialOnResults> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) FullScreenAds.maybeShowInterstitial();
      });
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
