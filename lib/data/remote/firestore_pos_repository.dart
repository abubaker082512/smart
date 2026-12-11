import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../../services/sync_service.dart';
import '../pos_repository.dart';

/// Web/Cloud-backed [PosRepository].
/// Uses Firebase Firestore (`shops/{uid}/...`) when signed in, and falls back to
/// an in-memory store with a seeded sample menu when not signed in yet.
class FirestorePosRepository implements PosRepository {
  static const _uuid = Uuid();

  AppSettings _memSettings = const AppSettings();
  final List<Category> _memCategories = [];
  final List<MenuItem> _memMenuItems = [];
  final List<Customer> _memCustomers = [];
  final List<OrderDetails> _memOrders = [];
  final List<CreditLedgerEntry> _memLedger = [];
  final List<StaffMember> _memStaff = [];
  final List<CashEntry> _memCashEntries = [];
  final List<PosUser> _memUsers = [];
  bool _memSeeded = false;
  bool _memUsersSeeded = false;

  String? get _uid {
    try {
      return FirebaseAuth.instance.currentUser?.uid ??
          SyncService.webSessionOverride?.uid;
    } catch (_) {
      return SyncService.webSessionOverride?.uid;
    }
  }

  DocumentReference<Map<String, dynamic>>? get _shopRef {
    final uid = _uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance.collection('shops').doc(uid);
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> seedSampleMenuIfEmpty() async {
    final shop = _shopRef;
    if (shop != null) {
      final snap = await shop.collection('categories').limit(1).get();
      if (snap.docs.isNotEmpty) return;
    } else {
      if (_memSeeded || _memCategories.isNotEmpty) return;
      _memSeeded = true;
    }

    final now = DateTime.now();
    final catBurgers = Category(
        id: _uuid.v4(), name: 'Burgers', sortOrder: 1, updatedAt: now);
    final catRolls = Category(
        id: _uuid.v4(), name: 'Rolls & Shawarma', sortOrder: 2, updatedAt: now);
    final catSides = Category(
        id: _uuid.v4(), name: 'Fries & Sides', sortOrder: 3, updatedAt: now);
    final catDrinks = Category(
        id: _uuid.v4(), name: 'Drinks', sortOrder: 4, updatedAt: now);

    for (final c in [catBurgers, catRolls, catSides, catDrinks]) {
      await saveCategory(c);
    }

    final zingerId = _uuid.v4();
    await saveMenuItem(MenuItem(
      id: zingerId,
      categoryId: catBurgers.id,
      name: 'Zinger Burger',
      basePricePkr: 450,
      updatedAt: now,
      variants: [
        ItemVariant(
            id: _uuid.v4(),
            menuItemId: zingerId,
            name: 'Single',
            pricePkr: 450,
            updatedAt: now),
        ItemVariant(
            id: _uuid.v4(),
            menuItemId: zingerId,
            name: 'Double',
            pricePkr: 700,
            updatedAt: now),
      ],
    ));
    await saveMenuItem(MenuItem(
      id: _uuid.v4(),
      categoryId: catBurgers.id,
      name: 'Beef Smash Burger',
      basePricePkr: 650,
      updatedAt: now,
    ));
    await saveMenuItem(MenuItem(
      id: _uuid.v4(),
      categoryId: catRolls.id,
      name: 'Chicken Shawarma',
      basePricePkr: 280,
      updatedAt: now,
    ));
    await saveMenuItem(MenuItem(
      id: _uuid.v4(),
      categoryId: catRolls.id,
      name: 'Zinger Paratha Roll',
      basePricePkr: 380,
      updatedAt: now,
    ));
    final friesId = _uuid.v4();
    await saveMenuItem(MenuItem(
      id: friesId,
      categoryId: catSides.id,
      name: 'Masala Fries',
      basePricePkr: 200,
      updatedAt: now,
      variants: [
        ItemVariant(
            id: _uuid.v4(),
            menuItemId: friesId,
            name: 'Regular',
            pricePkr: 200,
            updatedAt: now),
        ItemVariant(
            id: _uuid.v4(),
            menuItemId: friesId,
            name: 'Large',
            pricePkr: 350,
            updatedAt: now),
      ],
    ));
    await saveMenuItem(MenuItem(
      id: _uuid.v4(),
      categoryId: catDrinks.id,
      name: 'Cold Drink 345ml',
      basePricePkr: 120,
      updatedAt: now,
    ));
  }

  @override
  Future<AppSettings> getSettings() async {
    final shop = _shopRef;
    if (shop == null) return _memSettings;
    final doc = await shop.get();
    final d = doc.data();
    if (d == null) return _memSettings;
    return AppSettings(
      shopName: (d['shop_name'] as String?) ?? 'My POS Kitchen',
      shopAddress: (d['shop_address'] as String?) ?? 'Main Market, Lahore',
      shopPhone: (d['shop_phone'] as String?) ?? '0300-0000000',
      receiptFooter:
          (d['receipt_footer'] as String?) ?? 'Thank you for your visit!',
      taxPercent: (d['tax_percent'] as num?)?.toDouble() ?? 0.0,
      trackInventoryEnabled: (d['track_inventory_enabled'] as bool?) ?? false,
      managerPin: (d['manager_pin'] as String?) ?? '1234',
      defaultKotLanguage: (d['default_kot_language'] as String?) ?? 'ur',
    );
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _memSettings = settings;
    final shop = _shopRef;
    if (shop == null) return;
    await shop.set({
      'shop_name': settings.shopName,
      'shop_address': settings.shopAddress,
      'shop_phone': settings.shopPhone,
      'receipt_footer': settings.receiptFooter,
      'tax_percent': settings.taxPercent,
      'track_inventory_enabled': settings.trackInventoryEnabled,
      'manager_pin': settings.managerPin,
      'default_kot_language': settings.defaultKotLanguage,
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<List<Category>> getCategories({bool activeOnly = false}) async {
    final shop = _shopRef;
    if (shop == null) {
      final list = activeOnly
          ? _memCategories.where((c) => c.isActive).toList()
          : [..._memCategories];
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    }
    final snap = await shop.collection('categories').get();
    final list = snap.docs
        .map((d) => Category.fromMap({
              ...d.data(),
              'is_active': (d.data()['is_active'] == true ||
                      d.data()['is_active'] == 1)
                  ? 1
                  : 0,
            }))
        .where((c) => !activeOnly || c.isActive)
        .toList();
    list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  @override
  Future<void> saveCategory(Category category) async {
    final shop = _shopRef;
    if (shop == null) {
      _memCategories.removeWhere((c) => c.id == category.id);
      _memCategories.add(category);
      return;
    }
    await shop
        .collection('categories')
        .doc(category.id)
        .set(category.toCloudJson(), SetOptions(merge: true));
  }

  @override
  Future<void> deleteCategory(String categoryId) async {
    final shop = _shopRef;
    if (shop == null) {
      _memCategories.removeWhere((c) => c.id == categoryId);
      return;
    }
    await shop.collection('categories').doc(categoryId).delete();
  }

  @override
  Future<List<MenuItem>> getMenuItems({String? categoryId}) async {
    final shop = _shopRef;
    if (shop == null) {
      return _memMenuItems
          .where((m) => categoryId == null || m.categoryId == categoryId)
          .toList();
    }
    final itemSnap = await shop.collection('menu_items').get();
    final varSnap = await shop.collection('item_variants').get();
    final variantsByItem = <String, List<ItemVariant>>{};
    for (final d in varSnap.docs) {
      final v = ItemVariant.fromMap(d.data());
      variantsByItem.putIfAbsent(v.menuItemId, () => []).add(v);
    }
    return itemSnap.docs
        .map((d) {
          final data = d.data();
          return MenuItem.fromMap(
            {
              ...data,
              'is_available':
                  (data['is_available'] == true || data['is_available'] == 1)
                      ? 1
                      : 0,
              'track_inventory': (data['track_inventory'] == true ||
                      data['track_inventory'] == 1)
                  ? 1
                  : 0,
            },
            variants: variantsByItem[d.id] ?? const [],
          );
        })
        .where((m) => categoryId == null || m.categoryId == categoryId)
        .toList();
  }

  @override
  Future<void> saveMenuItem(MenuItem item) async {
    final shop = _shopRef;
    if (shop == null) {
      _memMenuItems.removeWhere((m) => m.id == item.id);
      _memMenuItems.add(item);
      return;
    }
    await shop
        .collection('menu_items')
        .doc(item.id)
        .set(item.toCloudJson(), SetOptions(merge: true));
    final existingVars = await shop
        .collection('item_variants')
        .where('menu_item_id', isEqualTo: item.id)
        .get();
    for (final d in existingVars.docs) {
      await d.reference.delete();
    }
    for (final v in item.variants) {
      await shop.collection('item_variants').doc(v.id).set(v.toCloudJson());
    }
  }

  @override
  Future<void> toggleItemAvailability(String itemId, bool isAvailable) async {
    final shop = _shopRef;
    if (shop == null) {
      final idx = _memMenuItems.indexWhere((m) => m.id == itemId);
      if (idx >= 0) {
        final cur = _memMenuItems[idx];
        _memMenuItems[idx] = MenuItem(
          id: cur.id,
          categoryId: cur.categoryId,
          name: cur.name,
          basePricePkr: cur.basePricePkr,
          isAvailable: isAvailable,
          trackInventory: cur.trackInventory,
          stockQty: cur.stockQty,
          updatedAt: DateTime.now(),
          variants: cur.variants,
        );
      }
      return;
    }
    await shop.collection('menu_items').doc(itemId).update({
      'is_available': isAvailable,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> deleteMenuItem(String itemId) async {
    final shop = _shopRef;
    if (shop == null) {
      _memMenuItems.removeWhere((m) => m.id == itemId);
      return;
    }
    await shop.collection('menu_items').doc(itemId).delete();
  }

  @override
  Future<List<Customer>> getCustomers({String query = ''}) async {
    final q = query.trim().toLowerCase();
    final shop = _shopRef;
    final list = shop == null
        ? [..._memCustomers]
        : (await shop.collection('customers').get())
            .docs
            .map((d) => Customer.fromMap(d.data()))
            .toList();
    final filtered = q.isEmpty
        ? list
        : list
            .where((c) =>
                c.name.toLowerCase().contains(q) || c.phone.contains(q))
            .toList();
    filtered.sort((a, b) => b.creditBalancePkr.compareTo(a.creditBalancePkr));
    return filtered;
  }

  @override
  Future<Customer?> getCustomerById(String id) async {
    final shop = _shopRef;
    if (shop == null) {
      return _memCustomers.where((c) => c.id == id).firstOrNull;
    }
    final doc = await shop.collection('customers').doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return Customer.fromMap(doc.data()!);
  }

  @override
  Future<Customer> saveCustomer(Customer customer) async {
    final shop = _shopRef;
    if (shop == null) {
      _memCustomers.removeWhere((c) => c.id == customer.id);
      _memCustomers.add(customer);
      return customer;
    }
    await shop
        .collection('customers')
        .doc(customer.id)
        .set(customer.toCloudJson(), SetOptions(merge: true));
    return customer;
  }

  @override
  Future<List<CreditLedgerEntry>> getCustomerLedger(String customerId) async {
    final shop = _shopRef;
    final list = shop == null
        ? _memLedger.where((e) => e.customerId == customerId).toList()
        : (await shop
                .collection('credit_ledger')
                .where('customer_id', isEqualTo: customerId)
                .get())
            .docs
            .map((d) => CreditLedgerEntry.fromMap(d.data()))
            .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<CreditLedgerEntry> receiveCreditPayment({
    required String customerId,
    required int amountPkr,
    required PaymentMethod viaMethod,
    DigitalChannel? digitalChannel,
    String note = '',
  }) async {
    final customer = await getCustomerById(customerId);
    if (customer == null) throw StateError('Customer not found');
    final newBalance = customer.creditBalancePkr - amountPkr;
    final now = DateTime.now();
    final updatedCustomer = Customer(
      id: customer.id,
      name: customer.name,
      phone: customer.phone,
      creditBalancePkr: newBalance,
      notes: customer.notes,
      updatedAt: now,
    );
    await saveCustomer(updatedCustomer);

    final channelLabel =
        digitalChannel != null ? ' (${digitalChannel.label})' : '';
    final fullNote = note.trim().isEmpty
        ? '${viaMethod.label}$channelLabel'
        : '${viaMethod.label}$channelLabel - ${note.trim()}';
    final entry = CreditLedgerEntry(
      id: _uuid.v4(),
      customerId: customerId,
      entryType: CreditEntryType.payment,
      amountPkr: amountPkr,
      balanceAfterPkr: newBalance,
      note: fullNote,
      createdAt: now,
    );

    final shop = _shopRef;
    if (shop == null) {
      _memLedger.add(entry);
    } else {
      await shop.collection('credit_ledger').doc(entry.id).set(entry.toMap());
    }
    return entry;
  }

  Future<int> _nextDailyNo(DateTime now) async {
    final orders = await getOrders(limit: 200);
    final today = orders.where((o) =>
        o.createdAt.year == now.year &&
        o.createdAt.month == now.month &&
        o.createdAt.day == now.day);
    int maxNo = 0;
    for (final o in today) {
      if (o.dailyOrderNo > maxNo) maxNo = o.dailyOrderNo;
    }
    return maxNo + 1;
  }

  @override
  Future<OrderDetails> createOrder({
    required List<CartLine> lines,
    required OrderType orderType,
    required OrderStatus status,
    int discountPkr = 0,
    double taxPercent = 0,
    String? customerId,
    StaffMember? staffMember,
    List<OrderPaymentInput> payments = const [],
  }) async {
    final now = DateTime.now();
    final orderId = _uuid.v4();
    final dailyNo = await _nextDailyNo(now);
    final subtotal = lines.fold<int>(0, (acc, l) => acc + l.lineTotalPkr);
    final clampedDiscount = discountPkr.clamp(0, subtotal);
    final taxable = subtotal - clampedDiscount;
    final taxPkr = (taxable * (taxPercent / 100)).round();
    final totalPkr = taxable + taxPkr;
    final commissionPkr = (staffMember != null &&
            staffMember.payType == StaffPayType.commission &&
            staffMember.commissionPercent > 0)
        ? (totalPkr * (staffMember.commissionPercent / 100)).round()
        : 0;

    final itemRecords = lines
        .map((l) => OrderItemRecord(
              id: _uuid.v4(),
              orderId: orderId,
              menuItemId: l.menuItemId,
              itemName: l.itemName,
              itemNameUr: l.itemNameUr,
              variantName: l.variantName,
              variantNameUr: l.variantNameUr,
              unitPricePkr: l.unitPricePkr,
              qty: l.qty,
              lineTotalPkr: l.lineTotalPkr,
            ))
        .toList();

    final paymentRecords = status == OrderStatus.completed
        ? payments
            .where((p) => p.amountPkr > 0)
            .map((p) => PaymentRecord(
                  id: _uuid.v4(),
                  orderId: orderId,
                  method: p.method,
                  digitalChannel: p.digitalChannel,
                  amountPkr: p.amountPkr,
                  createdAt: now,
                ))
            .toList()
        : <PaymentRecord>[];

    final customer =
        customerId != null ? await getCustomerById(customerId) : null;

    final details = OrderDetails(
      id: orderId,
      dailyOrderNo: dailyNo,
      orderType: orderType,
      status: status,
      subtotalPkr: subtotal,
      discountPkr: clampedDiscount,
      taxPkr: taxPkr,
      totalPkr: totalPkr,
      customerId: customerId,
      customerName: customer?.name,
      staffId: staffMember?.id,
      staffName: staffMember?.name,
      commissionPkr: commissionPkr,
      createdAt: now,
      updatedAt: now,
      items: itemRecords,
      payments: paymentRecords,
    );

    final shop = _shopRef;
    if (shop == null) {
      _memOrders.add(details);
    } else {
      await shop.collection('orders').doc(orderId).set(details.toOrderMap());
      for (final item in itemRecords) {
        await shop.collection('order_items').doc(item.id).set(item.toMap());
      }
      for (final pay in paymentRecords) {
        await shop.collection('payments').doc(pay.id).set(pay.toMap());
      }
    }

    if (status == OrderStatus.completed && customer != null) {
      final creditAmt = paymentRecords
          .where((p) => p.method == PaymentMethod.credit)
          .fold<int>(0, (acc, p) => acc + p.amountPkr);
      if (creditAmt > 0) {
        final newBal = customer.creditBalancePkr + creditAmt;
        await saveCustomer(Customer(
          id: customer.id,
          name: customer.name,
          phone: customer.phone,
          creditBalancePkr: newBal,
          notes: customer.notes,
          updatedAt: now,
        ));
        final entry = CreditLedgerEntry(
          id: _uuid.v4(),
          customerId: customer.id,
          orderId: orderId,
          entryType: CreditEntryType.charge,
          amountPkr: creditAmt,
          balanceAfterPkr: newBal,
          note: 'Order ${details.formattedOrderNo}',
          createdAt: now,
        );
        if (shop == null) {
          _memLedger.add(entry);
        } else {
          await shop
              .collection('credit_ledger')
              .doc(entry.id)
              .set(entry.toMap());
        }
      }
    }

    return details;
  }

  @override
  Future<OrderDetails> completeParkedOrder({
    required String orderId,
    required OrderType orderType,
    required int discountPkr,
    required double taxPercent,
    String? customerId,
    StaffMember? staffMember,
    required List<OrderPaymentInput> payments,
  }) async {
    final existing = await getOrderById(orderId);
    if (existing == null) throw StateError('Order not found');
    final now = DateTime.now();
    final subtotal = existing.subtotalPkr;
    final clampedDiscount = discountPkr.clamp(0, subtotal);
    final taxable = subtotal - clampedDiscount;
    final taxPkr = (taxable * (taxPercent / 100)).round();
    final totalPkr = taxable + taxPkr;
    final paymentRecords = payments
        .where((p) => p.amountPkr > 0)
        .map((p) => PaymentRecord(
              id: _uuid.v4(),
              orderId: orderId,
              method: p.method,
              digitalChannel: p.digitalChannel,
              amountPkr: p.amountPkr,
              createdAt: now,
            ))
        .toList();

    final updated = OrderDetails(
      id: existing.id,
      dailyOrderNo: existing.dailyOrderNo,
      orderType: orderType,
      status: OrderStatus.completed,
      subtotalPkr: subtotal,
      discountPkr: clampedDiscount,
      taxPkr: taxPkr,
      totalPkr: totalPkr,
      customerId: customerId,
      customerName: existing.customerName,
      staffId: staffMember?.id ?? existing.staffId,
      staffName: staffMember?.name ?? existing.staffName,
      commissionPkr: existing.commissionPkr,
      createdAt: existing.createdAt,
      updatedAt: now,
      items: existing.items,
      payments: paymentRecords,
    );

    final shop = _shopRef;
    if (shop == null) {
      _memOrders.removeWhere((o) => o.id == orderId);
      _memOrders.add(updated);
    } else {
      await shop
          .collection('orders')
          .doc(orderId)
          .set(updated.toOrderMap(), SetOptions(merge: true));
      for (final pay in paymentRecords) {
        await shop.collection('payments').doc(pay.id).set(pay.toMap());
      }
    }
    return updated;
  }

  @override
  Future<void> voidOrder(String orderId) async {
    final existing = await getOrderById(orderId);
    if (existing == null || existing.status == OrderStatus.voided) return;
    final now = DateTime.now();
    final shop = _shopRef;
    if (shop == null) {
      final idx = _memOrders.indexWhere((o) => o.id == orderId);
      if (idx >= 0) {
        final o = _memOrders[idx];
        _memOrders[idx] = OrderDetails(
          id: o.id,
          dailyOrderNo: o.dailyOrderNo,
          orderType: o.orderType,
          status: OrderStatus.voided,
          subtotalPkr: o.subtotalPkr,
          discountPkr: o.discountPkr,
          taxPkr: o.taxPkr,
          totalPkr: o.totalPkr,
          customerId: o.customerId,
          customerName: o.customerName,
          staffId: o.staffId,
          staffName: o.staffName,
          commissionPkr: o.commissionPkr,
          createdAt: o.createdAt,
          updatedAt: now,
          items: o.items,
          payments: o.payments,
        );
      }
    } else {
      await shop.collection('orders').doc(orderId).update({
        'status': OrderStatus.voided.dbValue,
        'updated_at': now.toIso8601String(),
      });
    }
  }

  @override
  Future<OrderDetails?> getOrderById(String orderId) async {
    final orders = await getOrders(limit: 200);
    return orders.where((o) => o.id == orderId).firstOrNull;
  }

  @override
  Future<List<OrderDetails>> getOrders({
    OrderStatus? status,
    int limit = 100,
  }) async {
    final shop = _shopRef;
    if (shop == null) {
      final list = status == null
          ? [..._memOrders]
          : _memOrders.where((o) => o.status == status).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list.take(limit).toList();
    }
    final orderSnap = await shop
        .collection('orders')
        .orderBy('created_at', descending: true)
        .limit(limit)
        .get();
    final itemSnap = await shop.collection('order_items').get();
    final paySnap = await shop.collection('payments').get();
    final itemsByOrder = <String, List<OrderItemRecord>>{};
    for (final d in itemSnap.docs) {
      final r = OrderItemRecord.fromMap(d.data());
      itemsByOrder.putIfAbsent(r.orderId, () => []).add(r);
    }
    final paysByOrder = <String, List<PaymentRecord>>{};
    for (final d in paySnap.docs) {
      final r = PaymentRecord.fromMap(d.data());
      paysByOrder.putIfAbsent(r.orderId, () => []).add(r);
    }

    return orderSnap.docs
        .map((d) {
          final m = d.data();
          return OrderDetails(
            id: m['id'] as String,
            dailyOrderNo: (m['daily_order_no'] as num).toInt(),
            orderType: OrderType.fromDb(m['order_type'] as String),
            status: OrderStatus.fromDb(m['status'] as String),
            subtotalPkr: (m['subtotal_pkr'] as num).toInt(),
            discountPkr: (m['discount_pkr'] as num?)?.toInt() ?? 0,
            taxPkr: (m['tax_pkr'] as num?)?.toInt() ?? 0,
            totalPkr: (m['total_pkr'] as num).toInt(),
            customerId: m['customer_id'] as String?,
            staffId: m['staff_id'] as String?,
            staffName: m['staff_name'] as String?,
            commissionPkr: (m['commission_pkr'] as num?)?.toInt() ?? 0,
            createdAt: DateTime.parse(m['created_at'] as String),
            updatedAt: DateTime.parse(m['updated_at'] as String),
            items: itemsByOrder[d.id] ?? const [],
            payments: paysByOrder[d.id] ?? const [],
          );
        })
        .where((o) => status == null || o.status == status)
        .toList();
  }

  @override
  Future<DailySummary> getDailySummary(DateTime date) async {
    final orders = await getOrders(limit: 200);
    final entries = await getCashEntries(limit: 200);
    bool sameDay(DateTime dt) =>
        dt.year == date.year && dt.month == date.month && dt.day == date.day;

    int completed = 0, voided = 0, gross = 0, disc = 0, tax = 0, net = 0;
    int cash = 0, digital = 0, credit = 0, comm = 0;
    for (final o in orders.where((o) => sameDay(o.createdAt))) {
      if (o.status == OrderStatus.completed) {
        completed++;
        gross += o.subtotalPkr;
        disc += o.discountPkr;
        tax += o.taxPkr;
        net += o.totalPkr;
        comm += o.commissionPkr;
        for (final p in o.payments) {
          switch (p.method) {
            case PaymentMethod.cash:
              cash += p.amountPkr;
            case PaymentMethod.digital:
              digital += p.amountPkr;
            case PaymentMethod.credit:
              credit += p.amountPkr;
          }
        }
      } else if (o.status == OrderStatus.voided) {
        voided++;
      }
    }

    int expenses = 0, cashouts = 0, extra = 0, payouts = 0;
    for (final e in entries.where((e) => sameDay(e.createdAt))) {
      switch (e.entryType) {
        case CashEntryType.expense:
          expenses += e.amountPkr;
        case CashEntryType.cashout:
          cashouts += e.amountPkr;
        case CashEntryType.ownerCashIn:
          extra += e.amountPkr;
        case CashEntryType.staffPayout:
          payouts += e.amountPkr;
      }
    }

    return DailySummary(
      date: date,
      completedOrders: completed,
      voidedOrders: voided,
      grossSalesPkr: gross,
      totalDiscountPkr: disc,
      totalTaxPkr: tax,
      netSalesPkr: net,
      cashSalesPkr: cash,
      digitalSalesPkr: digital,
      creditIssuedPkr: credit,
      creditCollectedCashPkr: 0,
      creditCollectedDigitalPkr: 0,
      expensesPkr: expenses,
      cashoutsPkr: cashouts,
      ownerCashInPkr: extra,
      staffPayoutsPkr: payouts,
      commissionEarnedPkr: comm,
    );
  }

  @override
  Future<List<StaffMember>> getStaffMembers({bool activeOnly = false}) async {
    final shop = _shopRef;
    final list = shop == null
        ? [..._memStaff]
        : (await shop.collection('staff_members').get())
            .docs
            .map((d) => StaffMember.fromMap({
                  ...d.data(),
                  'is_active': (d.data()['is_active'] == true ||
                          d.data()['is_active'] == 1)
                      ? 1
                      : 0,
                }))
            .toList();
    return list.where((s) => !activeOnly || s.isActive).toList();
  }

  @override
  Future<void> saveStaffMember(StaffMember staff) async {
    final shop = _shopRef;
    if (shop == null) {
      _memStaff.removeWhere((s) => s.id == staff.id);
      _memStaff.add(staff);
      return;
    }
    await shop
        .collection('staff_members')
        .doc(staff.id)
        .set(staff.toCloudJson(), SetOptions(merge: true));
  }

  @override
  Future<void> deleteStaffMember(String staffId) async {
    final shop = _shopRef;
    if (shop == null) {
      _memStaff.removeWhere((s) => s.id == staffId);
      return;
    }
    await shop.collection('staff_members').doc(staffId).delete();
  }

  @override
  Future<int> getStaffCommissionEarned(String staffId) async {
    final orders = await getOrders(status: OrderStatus.completed, limit: 200);
    return orders
        .where((o) => o.staffId == staffId)
        .fold<int>(0, (acc, o) => acc + o.commissionPkr);
  }

  @override
  Future<int> getStaffTotalPaid(String staffId) async {
    final entries = await getCashEntries(type: CashEntryType.staffPayout);
    return entries
        .where((e) => e.staffId == staffId)
        .fold<int>(0, (acc, e) => acc + e.amountPkr);
  }

  @override
  Future<List<CashEntry>> getCashEntries({
    CashEntryType? type,
    int limit = 200,
  }) async {
    final shop = _shopRef;
    final list = shop == null
        ? [..._memCashEntries]
        : (await shop
                .collection('cash_entries')
                .orderBy('created_at', descending: true)
                .limit(limit)
                .get())
            .docs
            .map((d) => CashEntry.fromMap(d.data()))
            .toList();
    final filtered = type == null
        ? list
        : list.where((e) => e.entryType == type).toList();
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered.take(limit).toList();
  }

  @override
  Future<CashEntry> addCashEntry({
    required CashEntryType entryType,
    required int amountPkr,
    String category = '',
    String? staffId,
    String? staffName,
    String note = '',
  }) async {
    final entry = CashEntry(
      id: _uuid.v4(),
      entryType: entryType,
      category: category.trim(),
      amountPkr: amountPkr,
      staffId: staffId,
      staffName: staffName,
      note: note.trim(),
      createdAt: DateTime.now(),
    );
    final shop = _shopRef;
    if (shop == null) {
      _memCashEntries.add(entry);
    } else {
      await shop.collection('cash_entries').doc(entry.id).set(entry.toMap());
    }
    return entry;
  }

  @override
  Future<void> deleteCashEntry(String id) async {
    final shop = _shopRef;
    if (shop == null) {
      _memCashEntries.removeWhere((e) => e.id == id);
      return;
    }
    await shop.collection('cash_entries').doc(id).delete();
  }

  @override
  Future<String> exportBackupJson() async {
    final data = {
      'exported_at': DateTime.now().toIso8601String(),
      'orders': (await getOrders(limit: 200)).map((o) => o.toOrderMap()).toList(),
      'customers': (await getCustomers()).map((c) => c.toCloudJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  @override
  Future<int> getPendingOutboxCount() async => 0;

  @override
  Future<void> seedDefaultUsersIfEmpty() async {
    final shop = _shopRef;
    if (shop != null) {
      final snap = await shop.collection('pos_users').limit(1).get();
      if (snap.docs.isNotEmpty) return;
    } else {
      if (_memUsersSeeded || _memUsers.isNotEmpty) return;
      _memUsersSeeded = true;
    }
    final now = DateTime.now();
    for (final u in [
      PosUser(
        id: _uuid.v4(),
        username: 'owner',
        password: 'owner123',
        displayName: 'Owner',
        role: PosUserRole.owner,
        updatedAt: now,
      ),
      PosUser(
        id: _uuid.v4(),
        username: 'manager',
        password: 'manager123',
        displayName: 'Manager',
        role: PosUserRole.manager,
        updatedAt: now,
      ),
      PosUser(
        id: _uuid.v4(),
        username: 'cashier',
        password: 'cashier123',
        displayName: 'Cashier',
        role: PosUserRole.cashier,
        updatedAt: now,
      ),
    ]) {
      await savePosUser(u);
    }
  }

  @override
  Future<List<PosUser>> getPosUsers() async {
    final shop = _shopRef;
    if (shop == null) return [..._memUsers];
    final snap = await shop.collection('pos_users').get();
    return snap.docs.map((d) => PosUser.fromMap(d.data())).toList();
  }

  @override
  Future<void> savePosUser(PosUser user) async {
    final shop = _shopRef;
    if (shop == null) {
      _memUsers.removeWhere((u) => u.id == user.id);
      _memUsers.add(user);
      return;
    }
    await shop
        .collection('pos_users')
        .doc(user.id)
        .set(user.toCloudJson(), SetOptions(merge: true));
  }

  @override
  Future<void> deletePosUser(String userId) async {
    final shop = _shopRef;
    if (shop == null) {
      _memUsers.removeWhere((u) => u.id == userId);
      return;
    }
    await shop.collection('pos_users').doc(userId).delete();
  }

  @override
  Future<PosUser?> authenticatePosUser(String username, String password) async {
    final users = await getPosUsers();
    final lower = username.trim().toLowerCase();
    return users
        .where((u) =>
            u.isActive &&
            u.username.toLowerCase() == lower &&
            u.password == password)
        .firstOrNull;
  }
}
