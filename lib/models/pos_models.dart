import '../utils/urdu_translator.dart';

enum OrderType {
  dineIn('dine_in', 'Dine-In', 'ڈائن ان'),
  takeaway('takeaway', 'Takeaway', 'ٹیک اوے'),
  delivery('delivery', 'Delivery', 'ڈیلیوری');

  const OrderType(this.dbValue, this.label, this.urduLabel);
  final String dbValue;
  final String label;
  final String urduLabel;

  String get bilingualLabel => '$label • $urduLabel';

  static OrderType fromDb(String value) => OrderType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => OrderType.takeaway,
      );
}

enum KotLanguage {
  ur('ur', 'اردو'),
  en('en', 'English');

  const KotLanguage(this.code, this.label);
  final String code;
  final String label;

  static KotLanguage fromCode(String? code) =>
      code == 'en' ? KotLanguage.en : KotLanguage.ur;
}

enum OrderStatus {
  parked('parked'),
  completed('completed'),
  voided('voided');

  const OrderStatus(this.dbValue);
  final String dbValue;

  static OrderStatus fromDb(String value) => OrderStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => OrderStatus.completed,
      );
}

enum PaymentMethod {
  cash('cash', 'Cash'),
  digital('digital', 'Digital'),
  credit('credit', 'Credit (Khata)');

  const PaymentMethod(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static PaymentMethod fromDb(String value) => PaymentMethod.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => PaymentMethod.cash,
      );
}

enum DigitalChannel {
  easypaisa('easypaisa', 'Easypaisa'),
  jazzcash('jazzcash', 'JazzCash'),
  bank('bank', 'Bank Transfer'),
  card('card', 'Card');

  const DigitalChannel(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static DigitalChannel? fromDb(String? value) {
    if (value == null) return null;
    return DigitalChannel.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => DigitalChannel.easypaisa,
    );
  }
}

enum CreditEntryType {
  charge('charge', 'Order Credit'),
  payment('payment', 'Payment Received'),
  voidReversal('void_reversal', 'Order Void Reversal');

  const CreditEntryType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static CreditEntryType fromDb(String value) =>
      CreditEntryType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => CreditEntryType.charge,
      );
}

enum StaffPayType {
  dailyWage('daily_wage', 'Daily Wage'),
  commission('commission', 'Commission (%)');

  const StaffPayType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static StaffPayType fromDb(String value) => StaffPayType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => StaffPayType.dailyWage,
      );
}

enum CashEntryType {
  expense('expense', 'Expense'),
  cashout('cashout', 'Cashout'),
  ownerCashIn('owner_cash_in', 'Owner Extra Cash'),
  staffPayout('staff_payout', 'Staff Payout');

  const CashEntryType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static CashEntryType fromDb(String value) => CashEntryType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => CashEntryType.expense,
      );
}

enum PosUserRole {
  owner('owner', 'Owner'),
  manager('manager', 'Manager'),
  cashier('cashier', 'Cashier');

  const PosUserRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  bool get isManagerOrOwner =>
      this == PosUserRole.owner || this == PosUserRole.manager;

  static PosUserRole fromDb(String value) => PosUserRole.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => PosUserRole.cashier,
      );
}

class PosUser {
  final String id;
  final String username;
  final String password;
  final String displayName;
  final PosUserRole role;
  final bool isActive;
  final DateTime updatedAt;

  const PosUser({
    required this.id,
    required this.username,
    required this.password,
    required this.displayName,
    required this.role,
    this.isActive = true,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'username': username,
        'password': password,
        'display_name': displayName,
        'role': role.dbValue,
        'is_active': isActive ? 1 : 0,
        'updated_at': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'username': username,
        'password': password,
        'display_name': displayName,
        'role': role.dbValue,
        'is_active': isActive,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory PosUser.fromMap(Map<String, dynamic> map) => PosUser(
        id: map['id'] as String,
        username: map['username'] as String,
        password: (map['password'] as String?) ?? '',
        displayName: (map['display_name'] as String?) ?? (map['username'] as String),
        role: PosUserRole.fromDb(map['role'] as String),
        isActive: (map['is_active'] == true || map['is_active'] == 1),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class Category {
  final String id;
  final String name;
  final String nameUr;
  final int sortOrder;
  final bool isActive;
  final DateTime updatedAt;

  const Category({
    required this.id,
    required this.name,
    this.nameUr = '',
    this.sortOrder = 0,
    this.isActive = true,
    required this.updatedAt,
  });

  String get effectiveNameUr => toUrduMenuText(name, nameUr);
  String get bilingualName =>
      effectiveNameUr.isEmpty ? name : '$name • $effectiveNameUr';

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'name_ur': nameUr,
        'sort_order': sortOrder,
        'is_active': isActive ? 1 : 0,
        'updated_at': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'name': name,
        'name_ur': nameUr,
        'sort_order': sortOrder,
        'is_active': isActive,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory Category.fromMap(Map<String, dynamic> map) => Category(
        id: map['id'] as String,
        name: map['name'] as String,
        nameUr: (map['name_ur'] as String?) ?? '',
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
        isActive: (map['is_active'] as num?) != 0,
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class ItemVariant {
  final String id;
  final String menuItemId;
  final String name;
  final String nameUr;
  final int pricePkr;
  final DateTime updatedAt;

  const ItemVariant({
    required this.id,
    required this.menuItemId,
    required this.name,
    this.nameUr = '',
    required this.pricePkr,
    required this.updatedAt,
  });

  String get effectiveNameUr => toUrduMenuText(name, nameUr);
  String get bilingualName =>
      effectiveNameUr.isEmpty ? name : '$name • $effectiveNameUr';

  Map<String, dynamic> toMap() => {
        'id': id,
        'menu_item_id': menuItemId,
        'name': name,
        'name_ur': nameUr,
        'price_pkr': pricePkr,
        'updated_at': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() => toMap();

  factory ItemVariant.fromMap(Map<String, dynamic> map) => ItemVariant(
        id: map['id'] as String,
        menuItemId: map['menu_item_id'] as String,
        name: map['name'] as String,
        nameUr: (map['name_ur'] as String?) ?? '',
        pricePkr: (map['price_pkr'] as num).toInt(),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class MenuItem {
  final String id;
  final String categoryId;
  final String name;
  final String nameUr;
  final int basePricePkr;
  final bool isAvailable;
  final bool trackInventory;
  final int? stockQty;
  final DateTime updatedAt;
  final List<ItemVariant> variants;

  const MenuItem({
    required this.id,
    required this.categoryId,
    required this.name,
    this.nameUr = '',
    required this.basePricePkr,
    this.isAvailable = true,
    this.trackInventory = false,
    this.stockQty,
    required this.updatedAt,
    this.variants = const [],
  });

  String get effectiveNameUr => toUrduMenuText(name, nameUr);

  Map<String, dynamic> toMap() => {
        'id': id,
        'category_id': categoryId,
        'name': name,
        'name_ur': nameUr,
        'base_price_pkr': basePricePkr,
        'is_available': isAvailable ? 1 : 0,
        'track_inventory': trackInventory ? 1 : 0,
        'stock_qty': stockQty,
        'updated_at': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'category_id': categoryId,
        'name': name,
        'name_ur': nameUr,
        'base_price_pkr': basePricePkr,
        'is_available': isAvailable,
        'track_inventory': trackInventory,
        'stock_qty': stockQty,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory MenuItem.fromMap(
    Map<String, dynamic> map, {
    List<ItemVariant> variants = const [],
  }) =>
      MenuItem(
        id: map['id'] as String,
        categoryId: map['category_id'] as String,
        name: map['name'] as String,
        nameUr: (map['name_ur'] as String?) ?? '',
        basePricePkr: (map['base_price_pkr'] as num).toInt(),
        isAvailable: (map['is_available'] as num?) != 0,
        trackInventory: (map['track_inventory'] as num?) == 1,
        stockQty: (map['stock_qty'] as num?)?.toInt(),
        updatedAt: DateTime.parse(map['updated_at'] as String),
        variants: variants,
      );
}

class Customer {
  final String id;
  final String name;
  final String phone;
  final int creditBalancePkr;
  final String notes;
  final DateTime updatedAt;

  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.creditBalancePkr = 0,
    this.notes = '',
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'credit_balance_pkr': creditBalancePkr,
        'notes': notes,
        'updated_at': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() => toMap();

  factory Customer.fromMap(Map<String, dynamic> map) => Customer(
        id: map['id'] as String,
        name: map['name'] as String,
        phone: (map['phone'] as String?) ?? '',
        creditBalancePkr: (map['credit_balance_pkr'] as num?)?.toInt() ?? 0,
        notes: (map['notes'] as String?) ?? '',
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class CartLine {
  final String menuItemId;
  final String itemName;
  final String itemNameUr;
  final String? variantName;
  final String variantNameUr;
  final int unitPricePkr;
  final int qty;

  const CartLine({
    required this.menuItemId,
    required this.itemName,
    this.itemNameUr = '',
    this.variantName,
    this.variantNameUr = '',
    required this.unitPricePkr,
    required this.qty,
  });

  int get lineTotalPkr => unitPricePkr * qty;

  String get displayName =>
      variantName == null ? itemName : '$itemName ($variantName)';

  String get displayNameUr {
    final base = toUrduMenuText(itemName, itemNameUr);
    if (variantName == null) return base;
    final v = toUrduMenuText(variantName!, variantNameUr);
    return '$base ($v)';
  }

  CartLine copyWith({int? qty}) => CartLine(
        menuItemId: menuItemId,
        itemName: itemName,
        itemNameUr: itemNameUr,
        variantName: variantName,
        variantNameUr: variantNameUr,
        unitPricePkr: unitPricePkr,
        qty: qty ?? this.qty,
      );
}

class OrderPaymentInput {
  final PaymentMethod method;
  final DigitalChannel? digitalChannel;
  final int amountPkr;

  const OrderPaymentInput({
    required this.method,
    this.digitalChannel,
    required this.amountPkr,
  });
}

class OrderItemRecord {
  final String id;
  final String orderId;
  final String menuItemId;
  final String itemName;
  final String itemNameUr;
  final String? variantName;
  final String variantNameUr;
  final int unitPricePkr;
  final int qty;
  final int lineTotalPkr;

  const OrderItemRecord({
    required this.id,
    required this.orderId,
    required this.menuItemId,
    required this.itemName,
    this.itemNameUr = '',
    this.variantName,
    this.variantNameUr = '',
    required this.unitPricePkr,
    required this.qty,
    required this.lineTotalPkr,
  });

  String get displayName =>
      variantName == null ? itemName : '$itemName ($variantName)';

  String get displayNameUr {
    final base = toUrduMenuText(itemName, itemNameUr);
    if (variantName == null) return base;
    final v = toUrduMenuText(variantName!, variantNameUr);
    return '$base ($v)';
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'order_id': orderId,
        'menu_item_id': menuItemId,
        'item_name': itemName,
        'item_name_ur': itemNameUr,
        'variant_name': variantName,
        'variant_name_ur': variantNameUr,
        'unit_price_pkr': unitPricePkr,
        'qty': qty,
        'line_total_pkr': lineTotalPkr,
      };

  factory OrderItemRecord.fromMap(Map<String, dynamic> map) => OrderItemRecord(
        id: map['id'] as String,
        orderId: map['order_id'] as String,
        menuItemId: map['menu_item_id'] as String,
        itemName: map['item_name'] as String,
        itemNameUr: (map['item_name_ur'] as String?) ?? '',
        variantName: map['variant_name'] as String?,
        variantNameUr: (map['variant_name_ur'] as String?) ?? '',
        unitPricePkr: (map['unit_price_pkr'] as num).toInt(),
        qty: (map['qty'] as num).toInt(),
        lineTotalPkr: (map['line_total_pkr'] as num).toInt(),
      );
}

class PaymentRecord {
  final String id;
  final String orderId;
  final PaymentMethod method;
  final DigitalChannel? digitalChannel;
  final int amountPkr;
  final DateTime createdAt;

  const PaymentRecord({
    required this.id,
    required this.orderId,
    required this.method,
    this.digitalChannel,
    required this.amountPkr,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'order_id': orderId,
        'method': method.dbValue,
        'digital_channel': digitalChannel?.dbValue,
        'amount_pkr': amountPkr,
        'created_at': createdAt.toIso8601String(),
      };

  factory PaymentRecord.fromMap(Map<String, dynamic> map) => PaymentRecord(
        id: map['id'] as String,
        orderId: map['order_id'] as String,
        method: PaymentMethod.fromDb(map['method'] as String),
        digitalChannel: DigitalChannel.fromDb(map['digital_channel'] as String?),
        amountPkr: (map['amount_pkr'] as num).toInt(),
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class OrderDetails {
  final String id;
  final int dailyOrderNo;
  final OrderType orderType;
  final OrderStatus status;
  final int subtotalPkr;
  final int discountPkr;
  final int taxPkr;
  final int totalPkr;
  final String? customerId;
  final String? customerName;
  final String? staffId;
  final String? staffName;
  final int commissionPkr;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<OrderItemRecord> items;
  final List<PaymentRecord> payments;

  const OrderDetails({
    required this.id,
    required this.dailyOrderNo,
    required this.orderType,
    required this.status,
    required this.subtotalPkr,
    required this.discountPkr,
    required this.taxPkr,
    required this.totalPkr,
    this.customerId,
    this.customerName,
    this.staffId,
    this.staffName,
    this.commissionPkr = 0,
    required this.createdAt,
    required this.updatedAt,
    required this.items,
    required this.payments,
  });

  String get formattedOrderNo => '#${dailyOrderNo.toString().padLeft(3, '0')}';

  Map<String, dynamic> toOrderMap() => {
        'id': id,
        'daily_order_no': dailyOrderNo,
        'order_type': orderType.dbValue,
        'status': status.dbValue,
        'subtotal_pkr': subtotalPkr,
        'discount_pkr': discountPkr,
        'tax_pkr': taxPkr,
        'total_pkr': totalPkr,
        'customer_id': customerId,
        'staff_id': staffId,
        'staff_name': staffName,
        'commission_pkr': commissionPkr,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}

class StaffMember {
  final String id;
  final String name;
  final String phone;
  final StaffPayType payType;
  final int dailyWagePkr;
  final double commissionPercent;
  final bool isActive;
  final DateTime updatedAt;

  const StaffMember({
    required this.id,
    required this.name,
    this.phone = '',
    required this.payType,
    this.dailyWagePkr = 0,
    this.commissionPercent = 0,
    this.isActive = true,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'pay_type': payType.dbValue,
        'daily_wage_pkr': dailyWagePkr,
        'commission_percent': commissionPercent,
        'is_active': isActive ? 1 : 0,
        'updated_at': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'pay_type': payType.dbValue,
        'daily_wage_pkr': dailyWagePkr,
        'commission_percent': commissionPercent,
        'is_active': isActive,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory StaffMember.fromMap(Map<String, dynamic> map) => StaffMember(
        id: map['id'] as String,
        name: map['name'] as String,
        phone: (map['phone'] as String?) ?? '',
        payType: StaffPayType.fromDb(map['pay_type'] as String),
        dailyWagePkr: (map['daily_wage_pkr'] as num?)?.toInt() ?? 0,
        commissionPercent:
            (map['commission_percent'] as num?)?.toDouble() ?? 0.0,
        isActive: (map['is_active'] as num?) != 0,
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class CashEntry {
  final String id;
  final CashEntryType entryType;
  final String category;
  final int amountPkr;
  final String? staffId;
  final String? staffName;
  final String note;
  final DateTime createdAt;

  const CashEntry({
    required this.id,
    required this.entryType,
    this.category = '',
    required this.amountPkr,
    this.staffId,
    this.staffName,
    this.note = '',
    required this.createdAt,
  });

  bool get isInflow => entryType == CashEntryType.ownerCashIn;

  Map<String, dynamic> toMap() => {
        'id': id,
        'entry_type': entryType.dbValue,
        'category': category,
        'amount_pkr': amountPkr,
        'staff_id': staffId,
        'staff_name': staffName,
        'note': note,
        'created_at': createdAt.toIso8601String(),
      };

  factory CashEntry.fromMap(Map<String, dynamic> map) => CashEntry(
        id: map['id'] as String,
        entryType: CashEntryType.fromDb(map['entry_type'] as String),
        category: (map['category'] as String?) ?? '',
        amountPkr: (map['amount_pkr'] as num).toInt(),
        staffId: map['staff_id'] as String?,
        staffName: map['staff_name'] as String?,
        note: (map['note'] as String?) ?? '',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class CreditLedgerEntry {
  final String id;
  final String customerId;
  final String? orderId;
  final CreditEntryType entryType;
  final int amountPkr;
  final int balanceAfterPkr;
  final String note;
  final DateTime createdAt;

  const CreditLedgerEntry({
    required this.id,
    required this.customerId,
    this.orderId,
    required this.entryType,
    required this.amountPkr,
    required this.balanceAfterPkr,
    this.note = '',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'customer_id': customerId,
        'order_id': orderId,
        'entry_type': entryType.dbValue,
        'amount_pkr': amountPkr,
        'balance_after_pkr': balanceAfterPkr,
        'note': note,
        'created_at': createdAt.toIso8601String(),
      };

  factory CreditLedgerEntry.fromMap(Map<String, dynamic> map) =>
      CreditLedgerEntry(
        id: map['id'] as String,
        customerId: map['customer_id'] as String,
        orderId: map['order_id'] as String?,
        entryType: CreditEntryType.fromDb(map['entry_type'] as String),
        amountPkr: (map['amount_pkr'] as num).toInt(),
        balanceAfterPkr: (map['balance_after_pkr'] as num).toInt(),
        note: (map['note'] as String?) ?? '',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class AppSettings {
  final String shopName;
  final String shopAddress;
  final String shopPhone;
  final String receiptFooter;
  final double taxPercent;
  final bool trackInventoryEnabled;
  final String managerPin;
  final String defaultKotLanguage;
  final String supabaseUrl;
  final String supabaseAnonKey;

  const AppSettings({
    this.shopName = 'My POS Kitchen',
    this.shopAddress = 'Main Market, Lahore',
    this.shopPhone = '0300-0000000',
    this.receiptFooter = 'Thank you for your visit!',
    this.taxPercent = 0.0,
    this.trackInventoryEnabled = false,
    this.managerPin = '1234',
    this.defaultKotLanguage = 'ur',
    this.supabaseUrl = '',
    this.supabaseAnonKey = '',
  });

  bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  bool get isDefaultKotUrdu => defaultKotLanguage != 'en';

  Map<String, dynamic> toMap() => {
        'id': 1,
        'shop_name': shopName,
        'shop_address': shopAddress,
        'shop_phone': shopPhone,
        'receipt_footer': receiptFooter,
        'tax_percent': taxPercent,
        'track_inventory_enabled': trackInventoryEnabled ? 1 : 0,
        'manager_pin': managerPin,
        'default_kot_language': defaultKotLanguage,
        'supabase_url': supabaseUrl,
        'supabase_anon_key': supabaseAnonKey,
      };

  factory AppSettings.fromMap(Map<String, dynamic> map) => AppSettings(
        shopName: (map['shop_name'] as String?) ?? 'My POS Kitchen',
        shopAddress: (map['shop_address'] as String?) ?? '',
        shopPhone: (map['shop_phone'] as String?) ?? '',
        receiptFooter:
            (map['receipt_footer'] as String?) ?? 'Thank you for your visit!',
        taxPercent: (map['tax_percent'] as num?)?.toDouble() ?? 0.0,
        trackInventoryEnabled: (map['track_inventory_enabled'] as num?) == 1,
        managerPin: (map['manager_pin'] as String?) ?? '1234',
        defaultKotLanguage:
            (map['default_kot_language'] as String?) ?? 'ur',
        supabaseUrl: (map['supabase_url'] as String?) ?? '',
        supabaseAnonKey: (map['supabase_anon_key'] as String?) ?? '',
      );

  AppSettings copyWith({
    String? shopName,
    String? shopAddress,
    String? shopPhone,
    String? receiptFooter,
    double? taxPercent,
    bool? trackInventoryEnabled,
    String? managerPin,
    String? defaultKotLanguage,
    String? supabaseUrl,
    String? supabaseAnonKey,
  }) =>
      AppSettings(
        shopName: shopName ?? this.shopName,
        shopAddress: shopAddress ?? this.shopAddress,
        shopPhone: shopPhone ?? this.shopPhone,
        receiptFooter: receiptFooter ?? this.receiptFooter,
        taxPercent: taxPercent ?? this.taxPercent,
        trackInventoryEnabled:
            trackInventoryEnabled ?? this.trackInventoryEnabled,
        managerPin: managerPin ?? this.managerPin,
        defaultKotLanguage: defaultKotLanguage ?? this.defaultKotLanguage,
        supabaseUrl: supabaseUrl ?? this.supabaseUrl,
        supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      );
}

class DailySummary {
  final DateTime date;
  final int completedOrders;
  final int voidedOrders;
  final int grossSalesPkr;
  final int totalDiscountPkr;
  final int totalTaxPkr;
  final int netSalesPkr;
  final int cashSalesPkr;
  final int digitalSalesPkr;
  final int creditIssuedPkr;
  final int creditCollectedCashPkr;
  final int creditCollectedDigitalPkr;
  final int expensesPkr;
  final int cashoutsPkr;
  final int ownerCashInPkr;
  final int staffPayoutsPkr;
  final int commissionEarnedPkr;

  const DailySummary({
    required this.date,
    required this.completedOrders,
    required this.voidedOrders,
    required this.grossSalesPkr,
    required this.totalDiscountPkr,
    required this.totalTaxPkr,
    required this.netSalesPkr,
    required this.cashSalesPkr,
    required this.digitalSalesPkr,
    required this.creditIssuedPkr,
    required this.creditCollectedCashPkr,
    required this.creditCollectedDigitalPkr,
    this.expensesPkr = 0,
    this.cashoutsPkr = 0,
    this.ownerCashInPkr = 0,
    this.staffPayoutsPkr = 0,
    this.commissionEarnedPkr = 0,
  });

  int get expectedCashInDrawerPkr =>
      (cashSalesPkr + creditCollectedCashPkr + ownerCashInPkr) -
      (expensesPkr + cashoutsPkr + staffPayoutsPkr);
}
