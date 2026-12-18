import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'revenuecat_store.dart';
import 'store.dart';

import '../state/app_state.dart';

/// RevenueCat public SDK keys are passed at build time, for example
/// `--dart-define=RC_ANDROID_KEY=goog_xxx --dart-define=RC_IOS_KEY=appl_xxx`.
/// Fail-closed: without a key for the current platform, on a configure
/// failure or offline, paid content stays LOCKED and the free tier stays
/// open. Only a Pro entitlement (live, or cached from an earlier one)
/// unlocks paid content; a missing key never unlocks it.
class BillingConfig {
  BillingConfig._();

  static const String androidKey = String.fromEnvironment('RC_ANDROID_KEY');
  static const String iosKey = String.fromEnvironment('RC_IOS_KEY');

  /// Entitlement identifier configured in RevenueCat.
  static const String entitlement = 'pro';

  /// Offering identifier of the discount offer shown when the first
  /// paywall is closed. 'welcome' is read as a fallback name.
  static const String discountOffering = 'discount';
  static const String welcomeOffering = 'welcome';

  static String get apiKey {
    if (kIsWeb) return '';
    return defaultTargetPlatform == TargetPlatform.iOS ? iosKey : androidKey;
  }

  /// Store product ids follow com.roidnet.pmpprep.`<product>`. Matching is done
  /// with "contains" because Google appends the base plan to subscription ids.
  static const String weekly = 'pro_weekly';
  static const String monthly = 'pro_monthly';
  static const String yearly = 'pro_yearly';
  static const String lifetime = 'pro_lifetime';

  /// Discount plans, shown only on the offer that follows closing the
  /// first paywall. Real store products created 2026-12-16:
  /// pro_yearly_discount ($44.99, was $59.99) and pro_lifetime_discount
  /// ($64.99, was $89.99), in the RevenueCat 'welcome' offering.
  static const String discountYearly = 'pro_yearly_discount';
  static const String discountLifetime = 'pro_lifetime_discount';

  /// The plan kinds the paywall orders and labels. Discount kinds come
  /// first so id matching prefers them: pro_yearly_discount contains
  /// pro_monthly as a substring.
  static const List<String> kinds = [
    discountYearly,
    discountLifetime,
    weekly,
    monthly,
    yearly,
    lifetime,
  ];

  static const List<String> discountKinds = [discountYearly, discountLifetime];
}

class BillingState {
  const BillingState({
    this.configured = false,
    this.pro = false,
    this.ready = false,
    this.current,
    this.welcome,
    this.loading = false,
    this.error,
  });

  final bool configured;
  final bool pro;

  /// True once the first entitlement check has settled (configured or
  /// not, success or failure). Before that, [pro] is only the cached
  /// value: a blocked screen waits for ready instead of flashing paid
  /// content or bouncing a subscriber whose entitlement is still loading.
  final bool ready;
  final StoreOfferings? current;
  final StoreOfferings? welcome;
  final bool loading;
  final String? error;

  /// True when free-tier limits and paywalls apply. Fail-closed: this is
  /// simply "not Pro", whether or not a store is configured.
  bool get gating => !pro;

  BillingState copyWith({
    bool? configured,
    bool? pro,
    bool? ready,
    StoreOfferings? current,
    StoreOfferings? welcome,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      BillingState(
        configured: configured ?? this.configured,
        pro: pro ?? this.pro,
        ready: ready ?? this.ready,
        current: current ?? this.current,
        welcome: welcome ?? this.welcome,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
      );
}

class BillingNotifier extends Notifier<BillingState> {
  static const _proKey = 'pro_cached';

  final Completer<void> _readyCompleter = Completer<void>();

  /// Settles when the first entitlement check has finished, however it
  /// finished. A caller that must not show a paywall to a subscriber
  /// (the one post-onboarding paywall) awaits this first, with its own
  /// timeout; after the timeout the gate is fail-closed.
  Future<void> ensureReady() => _readyCompleter.future;

  @override
  BillingState build() {
    final prefs = ref.watch(prefsProvider);
    Future.microtask(_init);
    var cachedPro = false;
    try {
      cachedPro = prefs.getBool(_proKey) ?? false;
    } catch (_) {
      cachedPro = false;
    }
    return BillingState(pro: cachedPro);
  }

  StoreGateway get _store => ref.read(storeGatewayProvider);

  void _setPro(bool pro) {
    ref.read(prefsProvider).setBool(_proKey, pro);
    state = state.copyWith(pro: pro);
  }

  Future<void> _init() async {
    try {
      await _store.configure();
      if (!_store.configured) {
        // No key: fail-closed. pro keeps its cached value, paid stays
        // locked for everyone else, and the check has settled.
        state = state.copyWith(ready: true);
        return;
      }
      state = state.copyWith(configured: true);
      _store.onEntitlementChanged(_setPro);
      try {
        _setPro(await _store.hasEntitlement());
      } catch (_) {
        // Entitlement failure must not skip the offerings fetch: an
        // empty paywall with no prices is the symptom the owner hit.
      }
      state = state.copyWith(ready: true);
      await refreshOfferings();
    } catch (_) {
      // Configure/entitlement failure (offline included): fail-closed,
      // and a cached Pro entitlement is NOT cleared by the failure.
      state = state.copyWith(error: 'init', ready: true);
    } finally {
      if (!_readyCompleter.isCompleted) _readyCompleter.complete();
    }
  }

  Future<void> refreshOfferings() async {
    if (!state.configured) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final offerings = await _store.loadOfferings();
      state = state.copyWith(
        current: offerings,
        welcome: offerings?.welcome == null
            ? null
            : StoreOfferings(plans: offerings!.welcome!),
        loading: false,
      );
    } catch (_) {
      state = state.copyWith(loading: false, error: 'offerings');
    }
  }

  /// Returns true when the purchase unlocked pro.
  Future<bool> buy(StorePlan plan) async {
    state = state.copyWith(loading: true, clearError: true);
    final outcome = await _store.buy(plan);
    switch (outcome) {
      case PurchaseOutcome.success:
        _setPro(await _store.hasEntitlement());
        state = state.copyWith(loading: false);
        return state.pro;
      case PurchaseOutcome.cancelled:
        state = state.copyWith(loading: false);
        return false;
      case PurchaseOutcome.failed:
        state = state.copyWith(loading: false, error: 'purchase');
        return false;
    }
  }

  Future<bool> restore() async {
    if (!state.configured) return false;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final pro = await _store.restore();
      _setPro(pro);
      state = state.copyWith(loading: false);
      return pro;
    } catch (_) {
      state = state.copyWith(loading: false, error: 'restore');
      return false;
    }
  }
}

/// Overridden with a fake in tests so the whole purchase path can run without
/// a store, a device or an account.
final storeGatewayProvider =
    Provider<StoreGateway>((ref) => RevenueCatStore());

final billingProvider =
    NotifierProvider<BillingNotifier, BillingState>(BillingNotifier.new);
