import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'billing.dart';
import 'store.dart';

/// The real store: RevenueCat over the platform billing library.
class RevenueCatStore implements StoreGateway {
  RevenueCatStore({this.welcomeOffering = BillingConfig.welcomeOffering});

  final String welcomeOffering;
  bool _configured = false;

  @override
  bool get configured => _configured;

  @override
  Future<void> configure() async {
    final key = BillingConfig.apiKey;
    if (key.isEmpty) return;
    await Purchases.configure(PurchasesConfiguration(key));
    _configured = true;
  }

  @override
  Future<bool> hasEntitlement() async {
    if (!_configured) return false;
    final info = await Purchases.getCustomerInfo();
    return info.entitlements.active.containsKey(BillingConfig.entitlement);
  }

  @override
  void onEntitlementChanged(void Function(bool pro) listener) {
    if (!_configured) return;
    Purchases.addCustomerInfoUpdateListener(
      (info) => listener(
        info.entitlements.active.containsKey(BillingConfig.entitlement),
      ),
    );
  }

  StorePlan _plan(Package p) {
    final id = p.storeProduct.identifier;
    var kind = '';
    // Longest match wins: pro_yearly_discount contains pro_monthly.
    for (final k in BillingConfig.kinds) {
      if (id.contains(k) && k.length > kind.length) kind = k;
    }
    return StorePlan(
      id: id,
      kind: kind,
      priceString: p.storeProduct.priceString,
      price: p.storeProduct.price,
      currency: p.storeProduct.currencyCode,
      hasIntroOffer: p.storeProduct.introductoryPrice != null,
    );
  }

  StoreOfferings? _offerings(Offering? o) {
    if (o == null) return null;
    final plans = <StorePlan>[];
    for (final p in o.availablePackages) {
      final plan = _plan(p);
      if (plan.kind.isNotEmpty) plans.add(plan);
    }
    return StoreOfferings(plans: plans);
  }

  @override
  Future<StoreOfferings?> loadOfferings() async {
    if (!_configured) return null;
    final all = await Purchases.getOfferings();
    final current = _offerings(all.current);
    final discount =
        _offerings(all.all[welcomeOffering]) ??
        _offerings(all.all[BillingConfig.discountOffering]);
    // Device-proof evidence: how many priced plans each offering gave.
    // Zero here with a configured key means the store returned no
    // products for this install (for example a sideloaded build while
    // no Play track carries it), not a missing key or offering.
    debugPrint(
      'Billing: offerings current=${current?.plans.length ?? -1} '
      'discount=${discount?.plans.length ?? -1} '
      'ids=${current?.plans.map((p) => p.id).join(',')}',
    );
    if (current == null) {
      return StoreOfferings(plans: const [], welcome: discount?.plans);
    }
    return StoreOfferings(plans: current.plans, welcome: discount?.plans);
  }

  @override
  Future<PurchaseOutcome> buy(StorePlan plan) async {
    if (!_configured) return PurchaseOutcome.failed;
    try {
      final all = await Purchases.getOfferings();
      Package? chosen;
      // Search EVERY offering, not only the current one: a welcome-offer
      // plan lives in its own offering, and looking only at current made
      // buying it report a false purchase failure.
      for (final offering in all.all.values) {
        for (final p in offering.availablePackages) {
          if (p.storeProduct.identifier == plan.id) chosen = p;
        }
      }
      if (chosen == null) {
        for (final p in all.current?.availablePackages ?? const <Package>[]) {
          if (p.storeProduct.identifier == plan.id) chosen = p;
        }
      }
      if (chosen == null) return PurchaseOutcome.failed;
      final result = await Purchases.purchase(PurchaseParams.package(chosen));
      final pro = result.customerInfo.entitlements.active.containsKey(
        BillingConfig.entitlement,
      );
      return pro ? PurchaseOutcome.success : PurchaseOutcome.failed;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return PurchaseOutcome.cancelled;
      }
      debugPrint('purchase failed: $code');
      return PurchaseOutcome.failed;
    }
  }

  @override
  Future<bool> restore() async {
    if (!_configured) return false;
    final info = await Purchases.restorePurchases();
    return info.entitlements.active.containsKey(BillingConfig.entitlement);
  }
}
