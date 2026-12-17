import 'dart:math';

import '../config/app_config.dart';
import '../models/question.dart';

/// The free/Pro gate over the question bank.
///
/// Free is 35% of every domain, capped at 100 questions per domain: the
/// FIRST questions of the domain in bank order, so the free set is
/// deterministic and identical on every device and launch. With the
/// shipped bank (422/548/459/562/337) every domain is over the cap, so
/// free is 100 per domain = 500 of 2,328 and 1,828 stay locked.
///
/// A rewarded ad unlocks [AppConfig.rewardedUnlockCount] more questions
/// in one domain (the next ones in bank order), persisted per domain and
/// stackable up to the domain size. Pro unlocks everything.
///
/// Fail-closed: the gate is built from [pro] alone. No RevenueCat key, a
/// configure failure or no network all leave pro false, so paid content
/// stays locked while the free set stays open; a cached Pro entitlement
/// passes pro true and unlocks everything.
///
/// [bank] must be in bank order (the repository preserves the JSON
/// order). A question that is not in the bank at all (a test fixture) is
/// not paid content and is never locked by this gate; every real entry
/// point filters its pool through [unlockedOnly] before starting, and
/// the quiz page re-checks with [isLocked] as a backstop.
class FreeTierGate {
  FreeTierGate({
    required List<Question> bank,
    required this.pro,
    this.rewardedUnlocks = const {},
  }) {
    for (final q in bank) {
      final index = _domainSizes[q.categoryId] ?? 0;
      _indexInDomain[q.id] = index;
      _domainSizes[q.categoryId] = index + 1;
    }
  }

  /// A gate over one domain's questions in bank order, for entry points
  /// that only hold that domain's list.
  factory FreeTierGate.forDomain({
    required List<Question> domainQuestions,
    required bool pro,
    Map<String, int> rewardedUnlocks = const {},
  }) =>
      FreeTierGate(
        bank: domainQuestions,
        pro: pro,
        rewardedUnlocks: rewardedUnlocks,
      );

  final bool pro;

  /// domainId -> extra questions unlocked by rewarded ads in that domain.
  final Map<String, int> rewardedUnlocks;

  final Map<String, int> _indexInDomain = {};
  final Map<String, int> _domainSizes = {};

  /// How many of [domainSize] questions are free before rewarded ads:
  /// 35% of the domain, capped at 100, never more than the domain.
  static int freeCountFor(int domainSize) {
    if (domainSize <= 0) return 0;
    final share =
        (domainSize * AppConfig.freeFractionPerDomain).ceil();
    return min(domainSize, min(AppConfig.freeCapPerDomain, share));
  }

  int domainSize(String domainId) => _domainSizes[domainId] ?? 0;

  /// Questions open in [domainId] right now: the whole domain for Pro,
  /// otherwise free + rewarded, capped at the domain size.
  int unlockedCount(String domainId) {
    final size = domainSize(domainId);
    if (pro) return size;
    final rewarded = rewardedUnlocks[domainId] ?? 0;
    return min(size, freeCountFor(size) + max(0, rewarded));
  }

  int lockedCount(String domainId) =>
      domainSize(domainId) - unlockedCount(domainId);

  int get totalUnlocked =>
      _domainSizes.keys.fold(0, (sum, d) => sum + unlockedCount(d));

  int get totalLocked =>
      _domainSizes.keys.fold(0, (sum, d) => sum + lockedCount(d));

  bool isUnlocked(Question q) {
    if (pro) return true;
    final index = _indexInDomain[q.id];
    if (index == null) return true; // not bank content; see class doc
    return index < unlockedCount(q.categoryId);
  }

  bool isLocked(Question q) => !isUnlocked(q);

  /// True only for a bank question this gate locks (the quiz backstop).
  bool isKnownLocked(Question q) =>
      !pro &&
      _indexInDomain.containsKey(q.id) &&
      _indexInDomain[q.id]! >= unlockedCount(q.categoryId);

  List<Question> unlockedOnly(Iterable<Question> pool) =>
      [for (final q in pool) if (isUnlocked(q)) q];

  List<Question> lockedOnly(Iterable<Question> pool) =>
      [for (final q in pool) if (isKnownLocked(q)) q];
}
