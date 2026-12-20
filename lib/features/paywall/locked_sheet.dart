import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ads/rewarded_ad.dart';
import '../../core/billing/billing.dart';
import '../../core/config/app_config.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/monetization/free_tier.dart';
import '../../core/state/app_state.dart';
import 'paywall_page.dart';

/// The sheet a locked tap opens: what is open, what is locked, and the
/// two ways through — Pro, or a rewarded ad that unlocks 10 more
/// questions in this domain. With no [domainId] it is a Pro-mode sheet
/// (challenge, diagnostic, weak-area drills) and only Pro is offered,
/// because a rewarded unlock is per domain and would not open the mode.
///
/// Never shown to a subscriber: callers check, and the sheet itself
/// closes if Pro arrives while it is open.
Future<void> showLockedSheet(BuildContext context, {String? domainId}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _LockedSheet(domainId: domainId),
  );
}

class _LockedSheet extends ConsumerStatefulWidget {
  const _LockedSheet({this.domainId});
  final String? domainId;

  @override
  ConsumerState<_LockedSheet> createState() => _LockedSheetState();
}

class _LockedSheetState extends ConsumerState<_LockedSheet> {
  bool _watching = false;

  Future<void> _watchAd(String domainId) async {
    if (_watching) return;
    setState(() => _watching = true);
    final earned = await ref.read(rewardedAdRunnerProvider)();
    if (!mounted) return;
    if (earned) {
      await ref
          .read(progressProvider.notifier)
          .addRewardedUnlock(domainId, AppConfig.rewardedUnlockCount);
    }
    if (!mounted) return;
    setState(() => _watching = false);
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

  @override
  Widget build(BuildContext context) {
    final billing = ref.watch(billingProvider);
    final progress = ref.watch(progressProvider);
    final theme = Theme.of(context);
    if (billing.pro) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }
    final domainId = widget.domainId;
    String body = context.tr('lockedProBody');
    var canWatchAd = false;
    if (domainId != null) {
      final questions =
          ref.watch(categoryQuestionsProvider(domainId)).value ?? const [];
      final gate = FreeTierGate.forDomain(
        domainQuestions: questions,
        pro: billing.pro,
        rewardedUnlocks: progress.rewardedUnlocks,
      );
      if (questions.isNotEmpty) {
        body = context.tr('lockedBody', {
          'free': '${gate.unlockedCount(domainId)}',
          'total': '${gate.domainSize(domainId)}',
          'locked': '${gate.lockedCount(domainId)}',
        });
        canWatchAd = gate.lockedCount(domainId) > 0;
      }
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.lock_outline, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr('lockedTitle'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.workspace_premium_outlined),
              label: Text(context.tr('unlockWithPro')),
              onPressed: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push(
                  '/paywall',
                  extra: PaywallArgs(
                    source: PaywallSource.limit,
                    domainId: domainId,
                  ),
                );
              },
            ),
            if (domainId != null && canWatchAd) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.ondemand_video_outlined),
                label: Text(
                  context.tr('watchAdUnlock', {
                    'n': '${AppConfig.rewardedUnlockCount}',
                  }),
                ),
                onPressed: _watching ? null : () => _watchAd(domainId),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
