import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/ads/banner_ad_bar.dart';
import 'core/ads/fullscreen_ads.dart';
import 'core/l10n/strings.dart';
import 'core/state/app_state.dart';
import 'core/theme/app_theme.dart';
import 'features/about/disclaimer_page.dart';
import 'features/guide/guide_pages.dart';
import 'features/exam/exam_page.dart';
import 'features/home/home_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/paywall/paywall_page.dart';
import 'core/billing/billing.dart';
import 'core/debug/shot_mode.dart';
import 'features/practice/practice_page.dart';
import 'features/quiz/quiz_page.dart';
import 'features/quiz/results_page.dart';
import 'features/quiz/session.dart';
import 'features/review/review_page.dart';
import 'features/search/search_page.dart';
import 'features/settings/settings_page.dart';
import 'features/stats/stats_page.dart';

final _router = GoRouter(
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _Shell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/home', builder: (_, _) => const HomePage())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/practice', builder: (_, _) => const PracticePage()),
          ],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/exam', builder: (_, _) => const ExamPage())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/review', builder: (_, _) => const ReviewPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/quiz',
      builder: (_, state) => QuizPage(config: state.extra as QuizConfig),
    ),
    GoRoute(
      path: '/results',
      builder: (_, state) => ResultsPage(outcome: state.extra as QuizOutcome),
    ),
    GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingPage()),
    GoRoute(
      path: '/paywall',
      builder: (_, state) =>
          PaywallPage(args: state.extra as PaywallArgs? ?? const PaywallArgs()),
    ),
    GoRoute(path: '/whatsnew', builder: (_, _) => const WhatsNewPage()),
    GoRoute(path: '/guides', builder: (_, _) => const StudyGuidesPage()),
    GoRoute(path: '/disclaimer', builder: (_, _) => const DisclaimerPage()),
    GoRoute(path: '/search', builder: (_, _) => const SearchPage()),
    GoRoute(path: '/stats', builder: (_, _) => const StatsPage()),
  ],
);

/// The app's router, exposed so a test can open a screen without depending on
/// a tap that a rebuild can move out from under it.
GoRouter get appRouter => _router;

class CdlPrepApp extends ConsumerWidget {
  const CdlPrepApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final billing = ref.watch(billingProvider); // starts billing; ads follow
    FullScreenAds.premium = billing.pro;
    final mode = switch (progress.themeCode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    // No ad on the way in: the banner lives in the shell above the bottom
    // navigation bar (see _Shell), and an app-open ad may only land on a
    // main tab past the first-run gate, never on onboarding or the paywall.
    final pastFirstRun = progress.onboarded && progress.disclaimerAccepted;
    FullScreenAds.canShowAppOpen = () {
      final loc = _router.routeInformationProvider.value.uri.path;
      const tabs = {'/home', '/practice', '/exam', '/review', '/settings'};
      return pastFirstRun && tabs.contains(loc);
    };
    return MaterialApp.router(
      routerConfig: _router,
      onGenerateTitle: (ctx) => ctx.tr('appName'),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(Brightness.light),
      darkTheme: AppTheme.build(Brightness.dark),
      themeMode: mode,
      locale: progress.localeCode == 'system'
          ? null
          : Locale(progress.localeCode),
      supportedLocales: const [Locale('en'), Locale('es'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        final theme = AppTheme.forLocale(
          Theme.of(context),
          Localizations.localeOf(context),
        );
        final media = MediaQuery.of(context);
        // Tablet layout: at 600dp and wider the content column is centered
        // at a readable width with slightly larger text, instead of the
        // phone layout stretched across the whole display. Phone widths
        // are untouched.
        final tablet = media.size.width >= 600;
        Widget content = child!;
        if (tablet) {
          content = ColoredBox(
            color: theme.scaffoldBackgroundColor,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: content,
              ),
            ),
          );
        }
        return Theme(
          data: theme,
          child: MediaQuery(
            data: media.copyWith(
              textScaler: tablet
                  ? const TextScaler.linear(1.12)
                  : media.textScaler,
            ),
            child: _FirstRunGate(child: content),
          ),
        );
      },
    );
  }
}

/// Routes a first-time user through onboarding and the disclaimer once.
class _FirstRunGate extends ConsumerWidget {
  const _FirstRunGate({required this.child});
  final Widget child;

  /// One fallback attempt per run for installs whose one-shot paywall was
  /// burned by the old disclaimer race (flag never marked, popup never
  /// shown). The disclaimer path remains the primary trigger.
  static bool _fallbackTried = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final shotRoute = debugShotRoute;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The builder context sits above the Router, so
      // GoRouter.of(context) throws here; use the instance.
      final router = _router;
      final loc = router.routeInformationProvider.value.uri.path;
      if (!progress.onboarded && loc != '/onboarding') {
        router.go('/onboarding');
      } else if (progress.onboarded &&
          !progress.disclaimerAccepted &&
          loc != '/disclaimer' &&
          loc != '/onboarding') {
        router.go('/disclaimer');
      } else if (progress.onboarded &&
          progress.disclaimerAccepted &&
          !progress.firstPaywallShown &&
          !_fallbackTried &&
          const {
            '/home',
            '/practice',
            '/exam',
            '/review',
            '/settings',
          }.contains(loc)) {
        _fallbackTried = true;
        final container = ProviderScope.containerOf(context);
        () async {
          try {
            await container
                .read(billingProvider.notifier)
                .ensureReady()
                .timeout(const Duration(seconds: 10));
          } catch (_) {}
          if (!container.read(billingProvider).gating) return;
          router.push(
            '/paywall',
            extra: const PaywallArgs(source: PaywallSource.onboarding),
          );
          await container
              .read(progressProvider.notifier)
              .markPaywall(first: true);
        }();
      } else if (kDebugMode &&
          progress.onboarded &&
          progress.disclaimerAccepted &&
          shotRoute != null) {
        // Debug screenshot run: open the requested screen once, then forget it
        // so the normal back stack behaves. The kDebugMode guard is the rule,
        // not the flag: a release build never registers this route.
        clearShotRoute();
        router.push(shotRoute);
      }
    });
    return child;
  }
}

class _Shell extends ConsumerStatefulWidget {
  const _Shell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  DateTime? _lastBack;
  StatefulNavigationShell get shell => widget.shell;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (shell.currentIndex != 0) {
          shell.goBranch(0);
          return;
        }
        final now = DateTime.now();
        if (_lastBack != null &&
            now.difference(_lastBack!) < const Duration(seconds: 2)) {
          SystemNavigator.pop();
          return;
        }
        _lastBack = now;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(context.tr('pressBackAgain')),
          ),
        );
      },
      child: Scaffold(
        body: shell,
        // The banner sits ABOVE the bottom navigation bar, in the same
        // column, so it can never render under the tab buttons. It
        // collapses to nothing until an ad loads and for subscribers.
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ref.watch(progressProvider).onboarded &&
                ref.watch(progressProvider).disclaimerAccepted)
              const BannerAdBar(),
            NavigationBar(
              height: 60,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: (i) =>
                  shell.goBranch(i, initialLocation: i == shell.currentIndex),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.view_kanban_outlined),
                  selectedIcon: const Icon(Icons.view_kanban),
                  label: context.tr('tabHome'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.assignment_outlined),
                  selectedIcon: const Icon(Icons.assignment),
                  label: context.tr('tabPractice'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.timer_outlined),
                  selectedIcon: const Icon(Icons.timer),
                  label: context.tr('tabExam'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.fact_check_outlined),
                  selectedIcon: const Icon(Icons.fact_check),
                  label: context.tr('tabReview'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined),
                  selectedIcon: const Icon(Icons.settings),
                  label: context.tr('tabSettings'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
