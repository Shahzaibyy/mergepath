import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/store_service.dart';

class EntitlementState {
  const EntitlementState({
    this.owned = const {},
    this.busy = false,
    this.price,
    this.lastError,
  });

  final Set<String> owned;
  final bool busy;
  final String? price;
  final String? lastError;

  bool get isPro => owned.contains(proProductId);

  EntitlementState copyWith({
    Set<String>? owned,
    bool? busy,
    String? price,
    String? lastError,
  }) => EntitlementState(
    owned: owned ?? this.owned,
    busy: busy ?? this.busy,
    price: price ?? this.price,
    lastError: lastError,
  );
}

class EntitlementCubit extends Cubit<EntitlementState> {
  EntitlementCubit({required this.repository, required this.store})
    : super(EntitlementState(owned: repository.load()));

  final EntitlementRepository repository;
  final StoreService store;

  Future<void> loadPrice() async {
    final price = await store.priceFor(proProductId);
    if (!isClosed) emit(state.copyWith(price: price));
  }

  Future<bool> buyPro() async {
    emit(state.copyWith(busy: true));
    final r = await store.buy(proProductId);
    if (r.status == PurchaseStatus.purchased) {
      final owned = {...state.owned, proProductId};
      await repository.save(owned);
      emit(state.copyWith(owned: owned, busy: false));
      return true;
    }
    emit(state.copyWith(busy: false, lastError: r.message ?? r.status.name));
    return false;
  }

  Future<void> restore() async {
    emit(state.copyWith(busy: true));
    final restored = await store.restore();
    final owned = {...state.owned, ...restored};
    await repository.save(owned);
    emit(state.copyWith(owned: owned, busy: false));
  }
}
