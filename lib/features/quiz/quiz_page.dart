import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/project_board.dart';
import '../../core/billing/billing.dart';
import '../../core/monetization/gate_provider.dart';
import '../../core/l10n/explanation_text.dart';
import '../../core/tts/read_aloud.dart';
import '../paywall/paywall_page.dart';
import 'session.dart';

class QuizPage extends ConsumerStatefulWidget {
  const QuizPage({super.key, required this.config});
  final QuizConfig config;

  @override
  ConsumerState<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends ConsumerState<QuizPage> {
  int _index = 0;
  final Map<int, int> _answers = {};
  int? _picked;
  bool _checked = false;
  late final Stopwatch _watch;
  Timer? _timer;
  int? _secondsLeft;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final blocked = mounted ? _blockedBy() : null;
      if (blocked != null) {
        context.pushReplacement(
          '/paywall',
          extra: PaywallArgs(source: blocked),
        );
      }
    });
    _watch = Stopwatch()..start();
    final limit = widget.config.timeLimitSec;
    if (limit != null) {
      _secondsLeft = limit;
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _secondsLeft = (_secondsLeft ?? 1) - 1);
        if ((_secondsLeft ?? 1) <= 0) _finish();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  QuizConfig get config => widget.config;

  void _pick(int i) {
    if (config.mode == QuizMode.practice && _checked) return;
    setState(() {
      _picked = i;
      if (config.mode == QuizMode.exam) _answers[_index] = i;
    });
  }

  Future<void> _check() async {
    if (_picked == null) return;
    final q = config.questions[_index];
    setState(() {
      _checked = true;
      _answers[_index] = _picked!;
    });
    await ref
        .read(progressProvider.notifier)
        .recordAnswer(q.id, _picked == q.answerIndex);
  }

  /// Free tier: weak-area drills are Pro, and one full mock exam per day.
  ///
  /// Returns the reason this screen cannot run for a free user, or null when it
  /// can. The reason is what the paywall's headline says, so it has to be the
  /// real one: a Pro mode is not an exhausted allowance, and a headline that
  /// names the wrong reason tells the reader something untrue about their own
  /// account.
  PaywallSource? _blockedBy() {
    if (!ref.read(billingProvider).gating) return null;
    if (config.proOnly) return PaywallSource.pro;
    // Backstop: a deep link or restored route carrying locked bank
    // questions never renders them for a free user. That one is the free
    // question allowance, so it keeps the limit headline.
    final gate = ref.read(freeTierGateProvider);
    if (gate != null && config.questions.any(gate.isKnownLocked)) {
      return PaywallSource.limit;
    }
    if (config.mode == QuizMode.exam &&
        ref.read(progressProvider).mocksToday >= AppConfig.freeMocksPerDay) {
      return PaywallSource.limit;
    }
    return null;
  }

  void _next() {
    if (_index >= config.questions.length - 1) {
      _finish();
      return;
    }
    setState(() {
      _index++;
      _picked = config.mode == QuizMode.exam ? _answers[_index] : null;
      _checked = false;
    });
  }

  Future<void> _finish() async {
    _timer?.cancel();
    final outcome = QuizOutcome(
      config: config,
      answers: Map.of(_answers),
      secondsUsed: _watch.elapsed.inSeconds,
    );
    if (config.mode == QuizMode.exam) {
      // Exam answers only count toward stats once, at the end.
      final notifier = ref.read(progressProvider.notifier);
      for (final e in _answers.entries) {
        final q = config.questions[e.key];
        await notifier.recordAnswer(q.id, e.value == q.answerIndex);
      }
      await notifier.recordExam(
        ExamResult(
          categoryId: config.categoryId,
          correct: outcome.correctCount,
          total: config.questions.length,
          passed:
              outcome.correctCount >=
              (config.questions.length * AppConfig.passScore).ceil(),
          secondsUsed: outcome.secondsUsed,
          dateIso: DateTime.now().toIso8601String(),
        ),
      );
    }
    if (!mounted) return;
    context.pushReplacement('/results', extra: outcome);
  }

  Future<bool> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('quitQuiz')),
        content: Text(ctx.tr('quitQuizBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('keepGoing')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('endSession')),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  String _fmtTime(int sec) =>
      '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final q = config.questions[_index];
    final progress = ref.watch(progressProvider);
    final bookmarked = progress.bookmarks.contains(q.id);
    final isExam = config.mode == QuizMode.exam;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmQuit() && context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(config.title),
          actions: [
            IconButton(
              icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
              onPressed: () =>
                  ref.read(progressProvider.notifier).toggleBookmark(q.id),
            ),
            if (_secondsLeft != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text(
                    _fmtTime(_secondsLeft!),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: (_secondsLeft! < 60)
                          ? AppColors.wrong(context)
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: TaskCard(
                accent: AppColors.amber,
                progress: (_index + 1) / config.questions.length,
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined, color: AppColors.indigo),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('questionOf', {
                        'current': '${_index + 1}',
                        'total': '${config.questions.length}',
                      }),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    const Icon(Icons.diamond, size: 16, color: AppColors.amber),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          q.question,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.35,
                              ),
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                      ReadAloudButton(
                        text:
                            '${q.question}. ${[for (var k = 0; k < q.choices.length; k++) '${String.fromCharCode(65 + k)}. ${q.choices[k]}'].join('. ')}',
                      ),
                    ],
                  ),
                  if (Localizations.localeOf(context).languageCode != 'en')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.tr('questionsEnglishNote'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < q.choices.length; i++)
                    _ChoiceTile(
                      text: q.choices[i],
                      index: i,
                      picked: _picked == i,
                      checked: _checked,
                      isCorrect: i == q.answerIndex,
                      showResult: !isExam && _checked,
                      onTap: () => _pick(i),
                    ),
                  if (!isExam && _checked) ...[
                    const SizedBox(height: 16),
                    _ExplanationCard(
                      correct: _picked == q.answerIndex,
                      question: q,
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: isExam
                      ? FilledButton(
                          onPressed: _picked == null ? null : _next,
                          child: Text(
                            _index == config.questions.length - 1
                                ? context.tr('finishQuiz')
                                : context.tr('nextQuestion'),
                          ),
                        )
                      : _checked
                      ? FilledButton(
                          onPressed: _next,
                          child: Text(
                            _index == config.questions.length - 1
                                ? context.tr('finishQuiz')
                                : context.tr('nextQuestion'),
                          ),
                        )
                      : FilledButton(
                          onPressed: _picked == null ? null : _check,
                          child: Text(context.tr('checkAnswer')),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.text,
    required this.index,
    required this.picked,
    required this.checked,
    required this.isCorrect,
    required this.showResult,
    required this.onTap,
  });

  final String text;
  final int index;
  final bool picked;
  final bool checked;
  final bool isCorrect;
  final bool showResult;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Color? border;
    Color? fill;
    IconData? icon;
    if (showResult) {
      if (isCorrect) {
        border = AppColors.correct(context);
        fill = AppColors.correctFill(context);
        icon = Icons.check_circle;
      } else if (picked) {
        border = AppColors.wrong(context);
        fill = AppColors.wrongFill(context);
        icon = Icons.cancel;
      }
    } else if (picked) {
      border = Theme.of(context).colorScheme.primary;
      fill = Theme.of(context).colorScheme.primary.withValues(alpha: 0.10);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: fill ?? Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: border ?? Theme.of(context).colorScheme.outlineVariant,
                width: border != null ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: (border ?? AppColors.indigo).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    String.fromCharCode(65 + index),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: border ?? AppColors.indigo,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 17, height: 1.35),
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Icon(
                    icon,
                    size: 20,
                    color: isCorrect
                        ? AppColors.correct(context)
                        : AppColors.wrong(context),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExplanationCard extends StatelessWidget {
  const _ExplanationCard({required this.correct, required this.question});
  final bool correct;
  final Question question;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  correct ? Icons.check_circle : Icons.cancel,
                  size: 18,
                  color: correct
                      ? AppColors.correct(context)
                      : AppColors.wrong(context),
                ),
                const SizedBox(width: 6),
                Text(
                  correct
                      ? context.tr('correctAnswer')
                      : context.tr('wrongAnswer'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: correct
                        ? AppColors.correct(context)
                        : AppColors.wrong(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('explanation'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            ExplanationText(question),
            if (question.why.length == question.choices.length) ...[
              const SizedBox(height: 10),
              Text(
                context.tr('whyEachOption'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              for (var i = 0; i < question.choices.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${i == question.answerIndex ? '✓' : '✗'} '
                    '${String.fromCharCode(65 + i)}. ${question.why[i]}',
                    textDirection: TextDirection.ltr,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
            const SizedBox(height: 10),
            Chip(
              avatar: const Icon(Icons.menu_book_outlined, size: 16),
              label: Text(
                '${context.tr('sourceLabel')}: ${question.source}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
