import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/local/pos_database.dart';
import '../data/pos_repository.dart';
import '../data/remote/firestore_pos_repository.dart';
import '../models/pos_models.dart';
import '../services/printer_service.dart';
import '../services/sync_service.dart';

final posDatabaseProvider = Provider<PosRepository>((ref) {
  final PosRepository repo =
      kIsWeb ? FirestorePosRepository() : PosDatabase();
  ref.onDispose(() => repo.close());
  return repo;
});

final printerServiceProvider = Provider<PrinterService>((ref) {
  return PrinterService();
});

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(posDatabaseProvider);
  final service = SyncService(db);
  ref.onDispose(() => service.dispose());
  return service;
});

final dataRefreshTickProvider =
    NotifierProvider<DataRefreshTick, int>(DataRefreshTick.new);

class DataRefreshTick extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final settingsProvider = FutureProvider<AppSettings>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getSettings();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getCategories();
});

final menuItemsProvider = FutureProvider<List<MenuItem>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getMenuItems();
});

final customersProvider = FutureProvider<List<Customer>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getCustomers();
});

final ordersProvider = FutureProvider<List<OrderDetails>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getOrders(limit: 100);
});

final pendingOutboxCountProvider = FutureProvider<int>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getPendingOutboxCount();
});

final staffMembersProvider = FutureProvider<List<StaffMember>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getStaffMembers();
});

final cashEntriesProvider = FutureProvider<List<CashEntry>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getCashEntries();
});

final posUsersProvider = FutureProvider<List<PosUser>>((ref) async {
  ref.watch(dataRefreshTickProvider);
  final db = ref.watch(posDatabaseProvider);
  return db.getPosUsers();
});

final currentPosUserProvider =
    NotifierProvider<CurrentPosUserNotifier, PosUser?>(
        CurrentPosUserNotifier.new);

class CurrentPosUserNotifier extends Notifier<PosUser?> {
  @override
  PosUser? build() => null;

  void setUser(PosUser? user) => state = user;
}

class CartState {
  final List<CartLine> lines;
  final OrderType orderType;
  final String? resumingParkedOrderId;

  const CartState({
    this.lines = const [],
    this.orderType = OrderType.takeaway,
    this.resumingParkedOrderId,
  });

  int get itemCount => lines.fold<int>(0, (sum, l) => sum + l.qty);
  int get subtotalPkr => lines.fold<int>(0, (sum, l) => sum + l.lineTotalPkr);

  CartState copyWith({
    List<CartLine>? lines,
    OrderType? orderType,
    String? resumingParkedOrderId,
    bool clearParkedId = false,
  }) =>
      CartState(
        lines: lines ?? this.lines,
        orderType: orderType ?? this.orderType,
        resumingParkedOrderId: clearParkedId
            ? null
            : (resumingParkedOrderId ?? this.resumingParkedOrderId),
      );
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() => const CartState();

  void addItem(MenuItem item, {ItemVariant? variant}) {
    final price = variant?.pricePkr ?? item.basePricePkr;
    final variantName = variant?.name;
    final existingIdx = state.lines.indexWhere(
      (l) => l.menuItemId == item.id && l.variantName == variantName,
    );

    final updated = [...state.lines];
    if (existingIdx >= 0) {
      final current = updated[existingIdx];
      updated[existingIdx] = current.copyWith(qty: current.qty + 1);
    } else {
      updated.add(
        CartLine(
          menuItemId: item.id,
          itemName: item.name,
          itemNameUr: item.nameUr,
          variantName: variantName,
          variantNameUr: variant?.nameUr ?? '',
          unitPricePkr: price,
          qty: 1,
        ),
      );
    }
    state = state.copyWith(lines: updated);
  }

  void updateQty(int index, int delta) {
    if (index < 0 || index >= state.lines.length) return;
    final updated = [...state.lines];
    final nextQty = updated[index].qty + delta;
    if (nextQty <= 0) {
      updated.removeAt(index);
    } else {
      updated[index] = updated[index].copyWith(qty: nextQty);
    }
    state = state.copyWith(lines: updated);
  }

  void setOrderType(OrderType type) {
    state = state.copyWith(orderType: type);
  }

  void loadParkedOrder(OrderDetails order) {
    final lines = order.items
        .map((i) => CartLine(
              menuItemId: i.menuItemId,
              itemName: i.itemName,
              itemNameUr: i.itemNameUr,
              variantName: i.variantName,
              variantNameUr: i.variantNameUr,
              unitPricePkr: i.unitPricePkr,
              qty: i.qty,
            ))
        .toList();
    state = CartState(
      lines: lines,
      orderType: order.orderType,
      resumingParkedOrderId: order.id,
    );
  }

  void clear() {
    state = const CartState();
  }
}
