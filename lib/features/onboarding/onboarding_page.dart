import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/project_board.dart';

/// Four short steps: welcome and language, license class, test date, daily
/// goal with a plan preview. The paywall follows right after the disclaimer.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  int _step = 0;
  String _klass = 'A';
  final Set<String> _endorsements = {};
  String _window = 'month';
  int _goal = AppConfig.defaultDailyGoal;

  static const _options = <String, String>{
    'people': 'People: leadership & teams',
    'process': 'Process: planning to closure',
    'business': 'Business environment',
    'agile': 'Agile & hybrid',
  };

  static const _steps = 4;

  Future<void> _finish() async {
    final n = ref.read(progressProvider.notifier);
    await n.completeOnboarding(_klass, _endorsements);
    await n.setTestWindow(_window);
    await n.setDailyGoal(_goal);
    if (mounted) context.go('/disclaimer');
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      0 => _welcome(context),
      1 => _classStep(context),
      2 => _dateStep(context),
      _ => _goalStep(context),
    };
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: MilestoneSteps(step: _step, total: _steps),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [body],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  if (_step > 0)
                    TextButton(
                      onPressed: () => setState(() => _step--),
                      child: Text(context.tr('back')),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      if (_step < _steps - 1) {
                        setState(() => _step++);
                      } else {
                        _finish();
                      }
                    },
                    child: Text(
                      _step < _steps - 1
                          ? context.tr('continue')
                          : context.tr('onboardingDone'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _welcome(BuildContext context) {
    final theme = Theme.of(context);
    final progress = ref.watch(progressProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        // The plan, drawn like a project schedule from the first screen.
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.indigoDeep,
                AppColors.indigo,
                AppColors.violet,
              ],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.view_kanban, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    context.tr('boardTimeline'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GanttChart(
                today: 0.18,
                height: 118,
                rows: const [
                  GanttRow(
                    start: 0,
                    end: 0.55,
                    progress: 0.45,
                    color: Color(0xFFA5B4FC),
                  ),
                  GanttRow(
                    start: 0.14,
                    end: 0.69,
                    progress: 0.25,
                    color: Color(0xFFC4B5FD),
                  ),
                  GanttRow(
                    start: 0.28,
                    end: 0.83,
                    progress: 0.1,
                    color: AppColors.amber,
                  ),
                  GanttRow(
                    start: 0.42,
                    end: 0.97,
                    progress: 0,
                    color: Color(0xFF5EEAD4),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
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
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          context.tr('welcomeTitle'),
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(context.tr('welcomeSub'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        for (final k in ['welcomeB1', 'welcomeB2', 'welcomeB3'])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(context.tr(k))),
              ],
            ),
          ),
        const SizedBox(height: 20),
        Text(
          context.tr('settingsLanguage'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (code, label) in [
              ('system', context.tr('langSystem')),
              ('en', 'English'),
              ('es', 'Español'),
              ('ar', 'العربية'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: progress.localeCode == code,
                onSelected: (_) =>
                    ref.read(progressProvider.notifier).setLocale(code),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(context.tr('translatedNote'), style: theme.textTheme.bodySmall),
      ],
    );
  }

  Widget _classStep(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('onboardingTitle'),
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          context.tr('onboardingSubtitle'),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        Text(context.tr('onboardingClass'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        RadioGroup<String>(
          groupValue: _klass,
          onChanged: (v) => setState(() => _klass = v ?? 'A'),
          child: Column(
            children: [
              for (final (code, title, desc) in [
                ('A', context.tr('classA'), context.tr('classADesc')),
                ('B', context.tr('classB'), context.tr('classBDesc')),
                ('C', context.tr('classC'), context.tr('classCDesc')),
              ])
                Card(
                  child: RadioListTile<String>(
                    value: code,
                    title: Text(title),
                    subtitle: Text(desc),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          context.tr('onboardingEndorsements'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _options.entries.where(
              (e) =>
                  (ref.watch(categoriesProvider).value ??
                          const <QuizCategory>[])
                      .any((c) => c.id == e.key),
            ))
              FilterChip(
                label: Text(context.cat(e.key, e.value)),
                selected: _endorsements.contains(e.key),
                onSelected: (sel) => setState(
                  () => sel
                      ? _endorsements.add(e.key)
                      : _endorsements.remove(e.key),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _dateStep(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('dateTitle'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(context.tr('dateSub'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        RadioGroup<String>(
          groupValue: _window,
          onChanged: (v) => setState(() => _window = v ?? 'month'),
          child: Column(
            children: [
              for (final w in ['soon', 'month', 'later', 'none'])
                Card(
                  child: RadioListTile<String>(
                    value: w,
                    title: Text(context.tr('date_$w')),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _goalStep(BuildContext context) {
    final theme = Theme.of(context);
    final total = ref.watch(allQuestionsProvider).value?.length ?? 0;
    final days = total == 0 ? 0 : (total / _goal).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('goalTitle'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(context.tr('goalSub'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final n in AppConfig.dailyGoalOptions)
              ChoiceChip(
                label: Text('$n'),
                selected: _goal == n,
                onSelected: (_) => setState(() => _goal = n),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              context.tr('goalPlan', {
                'n': '$_goal',
                'total': '$total',
                'days': '$days',
              }),
              style: theme.textTheme.titleMedium,
            ),
          ),
        ),
      ],
    );
  }
}
