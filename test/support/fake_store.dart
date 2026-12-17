// A store the tests own: four plans at fixed prices, no network, no account.
//
// It exists because the paywall used to carry a debug branch that invented four
// prices so an emulator could screenshot a selling screen. Those frames showed
// prices the app never shows, and a debug branch inside the shipping widget is one
// wrong flag away from putting a fake price in front of a buyer. The map is gone
// (spp commit 6c7c8ff) and anything that needs plan cards on screen now supplies
// them from here, which also means the frame says where the prices came from.
import 'package:pmpprep/core/billing/billing.dart';
import 'package:pmpprep/core/billing/store.dart';

class FakeStore implements StoreGateway {
  const FakeStore();

  /// The four plans the fake hands to any screen that needs them.
  static const List<StorePlan> plans = [
    StorePlan(
        id: 'pro_weekly',
        kind: BillingConfig.weekly,
        priceString: r'$7.99',
        price: 7.99,
        currency: 'USD'),
    StorePlan(
        id: 'pro_monthly',
        kind: BillingConfig.monthly,
        priceString: r'$14.99',
        price: 14.99,
        currency: 'USD'),
    StorePlan(
        id: 'pro_yearly',
        kind: BillingConfig.yearly,
        priceString: r'$59.99',
        price: 59.99,
        currency: 'USD'),
    StorePlan(
        id: 'pro_lifetime',
        kind: BillingConfig.lifetime,
        priceString: r'$89.99',
        price: 89.99,
        currency: 'USD'),
  ];

  @override
  bool get configured => true;

  @override
  Future<void> configure() async {}

  @override
  Future<bool> hasEntitlement() async => false;

  @override
  Future<StoreOfferings?> loadOfferings() async => const StoreOfferings(plans: [
        StorePlan(
            id: 'pro_weekly',
            kind: BillingConfig.weekly,
            priceString: r'$7.99',
            price: 7.99,
            currency: 'USD'),
        StorePlan(
            id: 'pro_monthly',
            kind: BillingConfig.monthly,
            priceString: r'$14.99',
            price: 14.99,
            currency: 'USD'),
        StorePlan(
            id: 'pro_yearly',
            kind: BillingConfig.yearly,
            priceString: r'$59.99',
            price: 59.99,
            currency: 'USD'),
        StorePlan(
            id: 'pro_lifetime',
            kind: BillingConfig.lifetime,
            priceString: r'$89.99',
            price: 89.99,
            currency: 'USD'),
      ], welcome: [
        StorePlan(
            id: 'pro_yearly_discount:yearly',
            kind: BillingConfig.discountYearly,
            priceString: r'$44.99',
            price: 44.99,
            currency: 'USD'),
        StorePlan(
            id: 'pro_lifetime_discount',
            kind: BillingConfig.discountLifetime,
            priceString: r'$64.99',
            price: 64.99,
            currency: 'USD'),
      ]);

  @override
  Future<PurchaseOutcome> buy(StorePlan plan) async => PurchaseOutcome.success;

  @override
  Future<bool> restore() async => false;

  @override
  void onEntitlementChanged(void Function(bool pro) listener) {}
}

/// A store that is not there: no key, no offering, nothing to buy. It stands in
/// for a build without a RevenueCat key so the paywall's override list keeps the
/// same length between pumps, which Riverpod requires.
class EmptyStore implements StoreGateway {
  const EmptyStore();

  @override
  bool get configured => false;

  @override
  Future<void> configure() async {}

  @override
  Future<bool> hasEntitlement() async => false;

  @override
  Future<StoreOfferings?> loadOfferings() async => null;

  @override
  Future<PurchaseOutcome> buy(StorePlan plan) async => PurchaseOutcome.failed;

  @override
  Future<bool> restore() async => false;

  @override
  void onEntitlementChanged(void Function(bool pro) listener) {}
}

/// A billing notifier that starts from a state the test chose.
///
/// The real notifier configures RevenueCat and then loads offerings, so a test
/// that wants plan cards on screen cannot get them by overriding the gateway
/// alone: without a compiled-in key the notifier stops before it ever asks. This
/// hands the screen the state directly, which is what "render it from a
/// test-supplied offering" means in practice.
class FakeBilling extends BillingNotifier {
  FakeBilling(this.initial);
  final BillingState initial;

  @override
  BillingState build() => initial;
}

