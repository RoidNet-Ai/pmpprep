import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ads/rewarded_ad.dart';
import '../../core/billing/billing.dart';
import '../../core/config/app_config.dart';
import '../../core/billing/store.dart';
import '../../core/l10n/digits.dart';
import '../../core/l10n/money.dart';
import '../../core/l10n/strings.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/project_board.dart';

/// Where the paywall was opened from. Only used to pick the headline.
enum PaywallSource { onboarding, result, limit, pro, settings }

class PaywallArgs {
  const PaywallArgs({
    this.source = PaywallSource.settings,
    this.welcome = false,
    this.domainId,
  });
  final PaywallSource source;
  final bool welcome;

  /// The domain a locked tap came from, when there is one: the paywall
  /// then also offers the rewarded-ad unlock for that domain.
  final String? domainId;
}

class PaywallPage extends ConsumerStatefulWidget {
  const PaywallPage({super.key, required this.args});
  final PaywallArgs args;

  @override
  ConsumerState<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends ConsumerState<PaywallPage> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    // A transient first-launch failure must not leave an empty paywall:
    // refetch when the page opens with no plans.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final billing = ref.read(billingProvider);
      if (billing.configured &&
          !billing.loading &&
          (billing.current?.plans.isEmpty ?? true)) {
        ref.read(billingProvider.notifier).refreshOfferings();
      }
    });
  }

  static const _order = [
    BillingConfig.discountYearly,
    BillingConfig.discountLifetime,
    BillingConfig.weekly,
    BillingConfig.monthly,
    BillingConfig.yearly,
    BillingConfig.lifetime,
  ];

  Map<String, StorePlan> _packages(StoreOfferings? o) {
    final out = <String, StorePlan>{};
    if (o == null) return out;
    for (final p in o.plans) {
      if (_order.contains(p.kind)) out[p.kind] = p;
    }
    return out;
  }

  String _defaultKind(Map<String, StorePlan> pk) {
    final w = ref.read(progressProvider).testWindow;
    if ((w == 'soon' || w == 'month') &&
        pk.containsKey(BillingConfig.monthly)) {
      return BillingConfig.monthly;
    }
    if (pk.containsKey(BillingConfig.yearly)) return BillingConfig.yearly;
    return pk.keys.isEmpty ? '' : pk.keys.first;
  }

  // Owner rule: closing the first paywall immediately shows the discount
  // offer with its real discount products and prices; closing that goes
  // home. If the discount offering has no priced plans (store has not
  // activated them yet), never show an empty offer: go home instead.
  Future<void> _close() async {
    if (!mounted) return;
    if (widget.args.welcome) {
      context.go('/home');
      return;
    }
    final billing = ref.read(billingProvider);
    final discount = billing.welcome;
    final hasDiscount =
        discount != null &&
        discount.plans.any((p) => BillingConfig.discountKinds.contains(p.kind));
    if (hasDiscount && !billing.pro) {
      context.pushReplacement(
        '/paywall',
        extra: PaywallArgs(
          source: widget.args.source,
          welcome: true,
          domainId: widget.args.domainId,
        ),
      );
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  bool _watchingAd = false;

  Future<void> _watchAd(String domainId) async {
    if (_watchingAd) return;
    setState(() => _watchingAd = true);
    final earned = await ref.read(rewardedAdRunnerProvider)();
    if (!mounted) return;
    if (earned) {
      await ref
          .read(progressProvider.notifier)
          .addRewardedUnlock(domainId, AppConfig.rewardedUnlockCount);
    }
    if (!mounted) return;
    setState(() => _watchingAd = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          earned
              ? context.tr('adRewardEarned', {
                  'n': '${AppConfig.rewardedUnlockCount}',
                })
              : context.tr('adUnavailable'),
        ),
      ),
    );
  }

  /// The per-week and per-month notes are amounts the app works out itself, not
  /// prices the store quoted, so they go through formatMoney: the currency decides
  /// how many decimals there are, the reader's language decides the digits, and
  /// the figure carries the approximate mark because the store's price is the
  /// price the buyer is charged.
  String _derived(BuildContext context, StorePlan p, int periods) {
    final locale = Localizations.localeOf(context).toString();
    return formatMoney(
      p.price / periods,
      p.currency,
      locale,
      approximate: true,
    );
  }

  String _perWeek(BuildContext context, StorePlan p) =>
      context.tr('perWeek', {'price': _derived(context, p, 52)});

  String _perMonth(BuildContext context, StorePlan p) =>
      context.tr('perMonth', {'price': _derived(context, p, 12)});

  @override
  Widget build(BuildContext context) {
    final billing = ref.watch(billingProvider);
    final offering = widget.args.welcome ? billing.welcome : billing.current;
    final pk = _packages(offering);
    final theme = Theme.of(context);
    if (billing.pro) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && context.canPop()) context.pop();
      });
    }
    if (_selected == null || !pk.containsKey(_selected)) {
      _selected = _defaultKind(pk);
    }
    final sel = pk[_selected];
    // The plan the page is acting on: the store package when one loaded, and
    // nothing otherwise. A debug branch used to draw four invented prices here so
    // an emulator could screenshot a selling paywall, and the frames it produced
    // were evidence of something the app never shows. Deleted 2026-12-13: a frame
    // that lies about the tree is worse than no frame.
    final activeKind = sel?.kind;
    // The store formats its own price; the app still owes the reader digits in
    // the script they are reading. This used to happen only on the debug demo
    // path, so a real Arabic screen showed Latin digits while every other number
    // in the app was Arabic-Indic.
    final langCode = Localizations.localeOf(context).languageCode;
    final headline = switch (widget.args.source) {
      // A Pro mode is not an exhausted allowance. Both used to arrive here as
      // PaywallSource.limit, so tapping a Pro mode told the reader they had used
      // today's free mock exam when they had not used one at all.
      PaywallSource.pro => context.tr('paywallProTitle'),
      PaywallSource.limit => context.tr('paywallLimitTitle'),
      PaywallSource.result => context.tr('paywallResultTitle'),
      _ => context.tr('paywallTitle'),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: context.tr('close'),
            icon: const Icon(Icons.close),
            onPressed: _close,
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              if (widget.args.welcome)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Chip(label: Text(context.tr('welcomeOffer'))),
                ),
              // Project-board header: Pro opens the whole schedule.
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
                        Expanded(
                          child: Text(
                            headline,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr('paywallSub'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 10),
                    GanttChart(
                      today: 0.3,
                      height: 96,
                      rows: const [
                        GanttRow(
                          start: 0,
                          end: 0.55,
                          progress: 1,
                          color: Color(0xFFA5B4FC),
                        ),
                        GanttRow(
                          start: 0.14,
                          end: 0.69,
                          progress: 0.6,
                          color: Color(0xFFC4B5FD),
                        ),
                        GanttRow(
                          start: 0.28,
                          end: 0.83,
                          progress: 0.3,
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
                        const Icon(
                          Icons.diamond,
                          size: 16,
                          color: AppColors.amber,
                        ),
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
              const SizedBox(height: 16),
              for (final k in [
                'paywallB1',
                'paywallB2',
                'paywallB3',
                'paywallB4',
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(context.tr(k))),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (pk.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: billing.loading
                        ? const CircularProgressIndicator()
                        : Column(
                            children: [
                              Text(
                                context.tr('plansUnavailable'),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () => ref
                                    .read(billingProvider.notifier)
                                    .refreshOfferings(),
                                child: Text(context.tr('retry')),
                              ),
                            ],
                          ),
                  ),
                )
              else
                for (final k in _order)
                  if (pk.containsKey(k))
                    _PlanCard(
                      selected: _selected == k,
                      onTap: () => setState(() => _selected = k),
                      title: context.tr('plan_$k'),
                      price: localizeDigits(pk[k]!.priceString, langCode),
                      note: switch (k) {
                        BillingConfig.yearly =>
                          '${_perWeek(context, pk[k]!)}  ·  ${_perMonth(context, pk[k]!)}',
                        BillingConfig.lifetime => context.tr(
                          'planLifetimeNote',
                        ),
                        BillingConfig.weekly => context.tr('planRenewsWeekly'),
                        BillingConfig.discountYearly => context.tr(
                          'planRenewsYearly',
                        ),
                        BillingConfig.discountLifetime => context.tr(
                          'planLifetimeNote',
                        ),
                        _ => context.tr('planRenewsMonthly'),
                      },
                      badge: k == BillingConfig.yearly
                          ? context.tr('planRecommended')
                          : null,
                    ),
              const SizedBox(height: 12),
              if (sel != null)
                FilledButton(
                  onPressed: billing.loading
                      ? null
                      : () async {
                          final ok = await ref
                              .read(billingProvider.notifier)
                              .buy(sel);
                          if (ok && context.mounted && context.canPop()) {
                            context.pop();
                          }
                        },
                  child: Text(
                    activeKind == BillingConfig.yearly && sel.hasIntroOffer
                        ? context.tr('ctaTrial')
                        : context.tr('ctaContinue'),
                  ),
                ),
              if (widget.args.domainId != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.ondemand_video_outlined),
                  label: Text(
                    context.tr('watchAdUnlock', {
                      'n': '${AppConfig.rewardedUnlockCount}',
                    }),
                  ),
                  onPressed: _watchingAd
                      ? null
                      : () => _watchAd(widget.args.domainId!),
                ),
              ],
              if (billing.error == 'purchase' || billing.error == 'restore')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    context.tr('purchaseFailed'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              // With no store there is nothing to restore, so the button would
              // do nothing at all: leave it out instead of leaving it dead.
              if (billing.configured)
                TextButton(
                  onPressed: billing.loading
                      ? null
                      : () => ref.read(billingProvider.notifier).restore(),
                  child: Text(context.tr('restorePurchases')),
                ),
              // The terms follow the plan actually selected. With none selected
              // there is no payment to describe, so no line is shown.
              if (activeKind != null)
                Text(
                  activeKind != BillingConfig.lifetime
                      ? context.tr('legalSub')
                      : context.tr('legalOneOff'),
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.selected,
    required this.onTap,
    required this.title,
    required this.price,
    required this.note,
    this.badge,
  });
  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String price;
  final String note;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // On the selected card the ground is the primary container, so everything
    // on it has to come from that pair: primary-on-primaryContainer is the
    // same colour twice and disappears.
    final fg = selected ? cs.onPrimaryContainer : cs.onSurface;
    final fgSoft = selected
        ? cs.onPrimaryContainer.withValues(alpha: 0.8)
        : cs.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? cs.primaryContainer : cs.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? cs.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? cs.onPrimaryContainer : cs.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(color: fg),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? cs.onPrimaryContainer
                                    : cs.primary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                badge!,
                                style: TextStyle(
                                  color: selected
                                      ? cs.primaryContainer
                                      : cs.onPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: fgSoft),
                      ),
                    ],
                  ),
                ),
                Text(
                  price,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One paywall after the first finished session, never to a subscriber.
/// Rendered invisibly on the results page; marks itself shown only after
/// the push actually happens.
class FirstResultPaywallTrigger extends ConsumerStatefulWidget {
  const FirstResultPaywallTrigger({super.key});
  @override
  ConsumerState<FirstResultPaywallTrigger> createState() =>
      _FirstResultPaywallTriggerState();
}

class _FirstResultPaywallTriggerState
    extends ConsumerState<FirstResultPaywallTrigger> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      final progress = ref.read(progressProvider);
      if (progress.resultPaywallShown || !progress.onboarded) return;
      try {
        await ref
            .read(billingProvider.notifier)
            .ensureReady()
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
      if (!mounted || !ref.read(billingProvider).gating) return;
      await ref.read(progressProvider.notifier).markPaywall(result: true);
      if (mounted) {
        context.push(
          '/paywall',
          extra: const PaywallArgs(source: PaywallSource.result),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
