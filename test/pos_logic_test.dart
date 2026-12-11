import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sunmi_pos/data/local/pos_database.dart';
import 'package:sunmi_pos/models/pos_models.dart';
import 'package:sunmi_pos/services/printer_service.dart';
import 'package:sunmi_pos/utils/pkr_format.dart';
import 'package:sunmi_pos/utils/urdu_translator.dart';

void main() {
  sqfliteFfiInit();

  late PosDatabase db;

  setUp(() async {
    db = PosDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    await db.database;
  });

  tearDown(() async {
    await db.close();
  });

  test('Default settings have Track Inventory OFF and 0% tax', () async {
    final settings = await db.getSettings();
    expect(settings.trackInventoryEnabled, isFalse);
    expect(settings.taxPercent, 0.0);
    expect(settings.managerPin, '1234');
  });

  test('Split payment, Khata payment, and Void reversal update balance accurately',
      () async {
    final now = DateTime.now();
    final customer = await db.saveCustomer(Customer(
      id: 'cust-1',
      name: 'Ali Khan',
      phone: '03001234567',
      updatedAt: now,
    ));

    final order = await db.createOrder(
      lines: const [
        CartLine(
          menuItemId: 'item-1',
          itemName: 'Zinger Burger',
          variantName: 'Double',
          unitPricePkr: 700,
          qty: 1,
        ),
        CartLine(
          menuItemId: 'item-2',
          itemName: 'Masala Fries',
          unitPricePkr: 200,
          qty: 1,
        ),
      ],
      orderType: OrderType.takeaway,
      status: OrderStatus.completed,
      customerId: customer.id,
      payments: const [
        OrderPaymentInput(method: PaymentMethod.cash, amountPkr: 500),
        OrderPaymentInput(method: PaymentMethod.credit, amountPkr: 400),
      ],
    );

    expect(order.totalPkr, 900);
    expect(order.formattedOrderNo, '#001');

    var updatedCust = await db.getCustomerById(customer.id);
    expect(updatedCust!.creditBalancePkr, 400);

    await db.receiveCreditPayment(
      customerId: customer.id,
      amountPkr: 150,
      viaMethod: PaymentMethod.digital,
      digitalChannel: DigitalChannel.easypaisa,
    );

    updatedCust = await db.getCustomerById(customer.id);
    expect(updatedCust!.creditBalancePkr, 250);

    final ledger = await db.getCustomerLedger(customer.id);
    expect(ledger.length, 2);

    await db.voidOrder(order.id);
    updatedCust = await db.getCustomerById(customer.id);
    expect(updatedCust!.creditBalancePkr, -150);
  });

  test('Park order, complete parked order, and compute DailySummary', () async {
    final parked = await db.createOrder(
      lines: const [
        CartLine(
          menuItemId: 'item-1',
          itemName: 'Chicken Shawarma',
          unitPricePkr: 280,
          qty: 2,
        ),
      ],
      orderType: OrderType.dineIn,
      status: OrderStatus.parked,
    );

    expect(parked.status, OrderStatus.parked);

    final completed = await db.completeParkedOrder(
      orderId: parked.id,
      orderType: OrderType.dineIn,
      discountPkr: 60,
      taxPercent: 0,
      payments: const [
        OrderPaymentInput(method: PaymentMethod.cash, amountPkr: 500),
      ],
    );

    expect(completed.status, OrderStatus.completed);
    expect(completed.totalPkr, 500);

    final summary = await db.getDailySummary(DateTime.now());
    expect(summary.completedOrders, 1);
    expect(summary.grossSalesPkr, 560);
    expect(summary.totalDiscountPkr, 60);
    expect(summary.netSalesPkr, 500);
    expect(summary.expectedCashInDrawerPkr, 500);
  });

  test('58mm receipt lines stay within 32 characters and format PKR', () async {
    expect(formatPkr(1250), 'Rs. 1,250');

    final order = await db.createOrder(
      lines: const [
        CartLine(
          menuItemId: 'item-1',
          itemName: 'Special Zinger Cheese Burger Extra',
          unitPricePkr: 550,
          qty: 2,
        ),
      ],
      orderType: OrderType.takeaway,
      status: OrderStatus.completed,
      payments: const [
        OrderPaymentInput(method: PaymentMethod.cash, amountPkr: 1100),
      ],
    );

    final printer = PrinterService();
    final lines = printer.buildCustomerReceiptLines(order, const AppSettings());
    for (final line in lines) {
      expect(line.text.length <= 32, isTrue,
          reason: 'Line exceeded 32 chars: "${line.text}"');
    }
    final allText = lines.map((l) => l.text).join('\n');
    expect(allText, contains('+92-333-5954599'));
    expect(allText, contains('www.abtit.online'));

    final pending = await db.getPendingOutboxCount();
    expect(pending, greaterThan(0));
  });

  test('Expenses, Cashouts, Owner Extra Cash, and 20% Commission balance drawer',
      () async {
    final now = DateTime.now();
    final waiter = StaffMember(
      id: 'staff-1',
      name: 'Bilal',
      payType: StaffPayType.commission,
      commissionPercent: 20,
      updatedAt: now,
    );
    await db.saveStaffMember(waiter);

    await db.createOrder(
      lines: const [
        CartLine(
          menuItemId: 'item-1',
          itemName: 'Zinger Burger',
          unitPricePkr: 500,
          qty: 1,
        ),
      ],
      orderType: OrderType.dineIn,
      status: OrderStatus.completed,
      staffMember: waiter,
      payments: const [
        OrderPaymentInput(method: PaymentMethod.cash, amountPkr: 500),
      ],
    );

    expect(await db.getStaffCommissionEarned(waiter.id), 100);

    await db.addCashEntry(
      entryType: CashEntryType.expense,
      amountPkr: 800,
      category: 'Gas',
    );
    await db.addCashEntry(
      entryType: CashEntryType.cashout,
      amountPkr: 200,
    );
    await db.addCashEntry(
      entryType: CashEntryType.staffPayout,
      amountPkr: 100,
      staffId: waiter.id,
      staffName: waiter.name,
    );

    var summary = await db.getDailySummary(now);
    // 500 cash sales - (800 expense + 200 cashout + 100 payout) = -600
    expect(summary.expectedCashInDrawerPkr, -600);

    // Owner adds extra cash to balance the minus
    await db.addCashEntry(
      entryType: CashEntryType.ownerCashIn,
      amountPkr: 600,
    );
    summary = await db.getDailySummary(now);
    expect(summary.expectedCashInDrawerPkr, 0);
  });

  test('Owner, Manager, and Cashier users authenticate and can be updated',
      () async {
    await db.seedDefaultUsersIfEmpty();
    final users = await db.getPosUsers();
    expect(users.length, 3);

    final cashier = await db.authenticatePosUser('cashier', 'cashier123');
    expect(cashier, isNotNull);
    expect(cashier!.role, PosUserRole.cashier);

    expect(await db.authenticatePosUser('cashier', 'wrong'), isNull);

    // Owner updates cashier password
    await db.savePosUser(PosUser(
      id: cashier.id,
      username: 'cashier1',
      password: 'newpass99',
      displayName: 'Counter Cashier',
      role: PosUserRole.cashier,
      updatedAt: DateTime.now(),
    ));
    expect(await db.authenticatePosUser('cashier', 'cashier123'), isNull);
    final updated = await db.authenticatePosUser('cashier1', 'newpass99');
    expect(updated?.displayName, 'Counter Cashier');
  });

  test('Urdu menu names persist and Urdu KOT renders valid 384px PNG image',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final now = DateTime.now();
    await db.saveCategory(Category(
      id: 'cat-ur',
      name: 'Burgers',
      nameUr: 'برگرز',
      updatedAt: now,
    ));
    await db.saveMenuItem(MenuItem(
      id: 'item-ur',
      categoryId: 'cat-ur',
      name: 'Zinger Burger',
      nameUr: 'زنگر برگر',
      basePricePkr: 450,
      updatedAt: now,
    ));

    final items = await db.getMenuItems();
    expect(items.first.nameUr, 'زنگر برگر');

    final order = await db.createOrder(
      lines: const [
        CartLine(
          menuItemId: 'item-ur',
          itemName: 'Zinger Burger',
          itemNameUr: 'زنگر برگر',
          unitPricePkr: 450,
          qty: 2,
        ),
      ],
      orderType: OrderType.takeaway,
      status: OrderStatus.completed,
      payments: const [
        OrderPaymentInput(method: PaymentMethod.cash, amountPkr: 900),
      ],
    );

    expect(order.items.first.displayNameUr, 'زنگر برگر');
    final png = await PrinterService().renderUrduKotImage(order);
    expect(png.length, greaterThan(100));
    expect(png.sublist(0, 4), [137, 80, 78, 71]);
  });

  test('English-only menu names auto-translate to Urdu and cloud pull syncs to SQLite',
      () async {
    expect(toUrduMenuText('daal maash'), 'دال ماش');
    expect(toUrduMenuText('roti'), 'روٹی');
    expect(toUrduMenuText('Beef Smash Burger'), 'بیف سمیش برگر');
    expect(toUrduMenuText('Chicken Shawarma'), 'چکن شوارما');

    await db.applyCloudSnapshot(
      shopDoc: {'shop_name': 'Cloud Restaurant'},
      collections: {
        'categories': [
          {
            'id': 'c-cloud',
            'name': 'Biryani',
            'name_ur': 'بریانی',
            'sort_order': 1,
            'is_active': true,
            'updated_at': DateTime.now().toIso8601String(),
          }
        ],
        'menu_items': [
          {
            'id': 'm-cloud',
            'category_id': 'c-cloud',
            'name': 'Chicken Biryani',
            'name_ur': '',
            'base_price_pkr': 350,
            'is_available': true,
            'track_inventory': false,
            'updated_at': DateTime.now().toIso8601String(),
          }
        ],
      },
    );

    final settings = await db.getSettings();
    expect(settings.shopName, 'Cloud Restaurant');
    final items = await db.getMenuItems();
    expect(items.first.name, 'Chicken Biryani');
    expect(items.first.effectiveNameUr, 'چکن بریانی');
    expect(await db.getPendingOutboxCount(), 0);
  });

  test('Madina weekly menu loads all 5 categories and 40 bilingual items and removes old test menu',
      () async {
    final now = DateTime.now();
    await db.saveCategory(Category(id: 'old-cat', name: 'Old Burgers', updatedAt: now));
    await db.saveMenuItem(MenuItem(
      id: 'old-item',
      categoryId: 'old-cat',
      name: 'Old Zinger',
      basePricePkr: 450,
      updatedAt: now,
    ));

    await db.loadMadinaWeeklyMenu();
    final cats = await db.getCategories();
    final items = await db.getMenuItems();
    expect(cats.length, 5);
    expect(items.length, 40);
    expect(cats.any((c) => c.id == 'old-cat'), isFalse);
    expect(items.any((m) => m.id == 'old-item'), isFalse);
    final karahi = items.firstWhere((m) => m.id == 'm-karahi-full');
    expect(karahi.basePricePkr, 2100);
    expect(karahi.nameUr, 'چکن کڑاہی فل');
    final biryani = items.firstWhere((m) => m.id == 'm-chicken-biryani');
    expect(biryani.variants.length, 2);
  });
}
