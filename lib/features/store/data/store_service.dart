import '../../../core/persistence/key_value_store.dart';

/// The one product this game sells: "Pro" (the mockups' Remove Ads pack).
/// Since the game has no ads, Pro grants unlimited Undo / Hint and unlocks
/// every theme.
const proProductId = 'merge_path_pro';

enum PurchaseStatus { purchased, cancelled, pending, error }

class PurchaseResult {
  const PurchaseResult(this.status, {this.message});
  final PurchaseStatus status;
  final String? message;
}

/// Store abstraction. A real build can implement this with `in_app_purchase`
/// (which talks to the OS store, not your own backend). The default
/// [LocalStubStoreService] works fully offline.
abstract interface class StoreService {
  /// Human readable price, or null if the store is unavailable.
  Future<String?> priceFor(String productId);
  Future<PurchaseResult> buy(String productId);
  Future<Set<String>> restore();
}

/// Offline stub: approves purchases locally. Use it for development and
/// for builds distributed as a paid or free app without IAP.
///
/// Replace with a real store adapter before shipping paid IAP.
class LocalStubStoreService implements StoreService {
  LocalStubStoreService({this.simulateCancel = false});

  final bool simulateCancel;
  final Set<String> _owned = {};

  @override
  Future<String?> priceFor(String productId) async => r'$1.99';

  @override
  Future<PurchaseResult> buy(String productId) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (simulateCancel) return const PurchaseResult(PurchaseStatus.cancelled);
    _owned.add(productId);
    return const PurchaseResult(PurchaseStatus.purchased);
  }

  @override
  Future<Set<String>> restore() async => Set.of(_owned);
}

/// Source of truth for what the player owns, cached on device so it works
/// offline forever after purchase.
class EntitlementRepository {
  EntitlementRepository(this._store);

  static const _key = 'entitlements.v1';
  final KeyValueStore _store;

  Set<String> load() {
    final json = _store.getJson(_key);
    return {...((json?['owned'] as List?) ?? const []).cast<String>()};
  }

  Future<void> save(Set<String> owned) =>
      _store.setJson(_key, {'owned': owned.toList()..sort()});
}
