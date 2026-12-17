import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../billing/billing.dart';
import '../data/question_repository.dart';
import '../state/app_state.dart';
import 'free_tier.dart';

/// The live free/Pro gate over the whole bank, rebuilt whenever the
/// entitlement or the rewarded unlocks change. Null until the bank loads.
final freeTierGateProvider = Provider<FreeTierGate?>((ref) {
  final bank = ref.watch(allQuestionsProvider).value;
  if (bank == null || bank.isEmpty) return null;
  return FreeTierGate(
    bank: bank,
    pro: ref.watch(billingProvider).pro,
    rewardedUnlocks: ref.watch(progressProvider).rewardedUnlocks,
  );
});
