// ignore_for_file: annotate_overrides
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../madina_menu_seed.dart';
import '../pos_repository.dart';

class PosDatabase implements PosRepository {
  PosDatabase({this.factory, this.customPath});

  final DatabaseFactory? factory;
  final String? customPath;
  Database? _db;
  static const _uuid = Uuid();

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbFactory = factory ?? databaseFactory;
    final dbPath = customPath ??
        p.join(await dbFactory.getDatabasesPath(), 'sunmi_pos_v1.db');

    _db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 6,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _db!;
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE orders ADD COLUMN staff_id TEXT');
      await db.execute('ALTER TABLE orders ADD COLUMN staff_name TEXT');
      await db.execute(
          'ALTER TABLE orders ADD COLUMN commission_pkr INTEGER NOT NULL DEFAULT 0');
      await _createV2Tables(db);
    }
    if (oldVersion < 3) {
      await _createV3Tables(db);
    }
    if (oldVersion < 4) {
      await db.execute(
          "ALTER TABLE categories ADD COLUMN name_ur TEXT NOT NULL DEFAULT ''");
      await db.execute(
          "ALTER TABLE menu_items ADD COLUMN name_ur TEXT NOT NULL DEFAULT ''");
      await db.execute(
          "ALTER TABLE item_variants ADD COLUMN name_ur TEXT NOT NULL DEFAULT ''");
      await db.execute(
          "ALTER TABLE order_items ADD COLUMN item_name_ur TEXT NOT NULL DEFAULT ''");
      await db.execute(
          "ALTER TABLE order_items ADD COLUMN variant_name_ur TEXT NOT NULL DEFAULT ''");
      await db.execute(
          "ALTER TABLE app_settings ADD COLUMN default_kot_language TEXT NOT NULL DEFAULT 'ur'");
    }
    if (oldVersion < 6) {
      await _seedMadinaIntoDb(db, removeOthers: true);
    }
  }

  Future<void> _createV3Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pos_users (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        display_name TEXT NOT NULL,
        role TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS staff_members (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        pay_type TEXT NOT NULL,
        daily_wage_pkr INTEGER NOT NULL DEFAULT 0,
        commission_percent REAL NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_entries (
        id TEXT PRIMARY KEY,
        entry_type TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '',
        amount_pkr INTEGER NOT NULL,
        staff_id TEXT,
        staff_name TEXT,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        name_ur TEXT NOT NULL DEFAULT '',
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE menu_items (
        id TEXT PRIMARY KEY,
        category_id TEXT NOT NULL,
        name TEXT NOT NULL,
        name_ur TEXT NOT NULL DEFAULT '',
        base_price_pkr INTEGER NOT NULL,
        is_available INTEGER NOT NULL DEFAULT 1,
        track_inventory INTEGER NOT NULL DEFAULT 0,
        stock_qty INTEGER,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE item_variants (
        id TEXT PRIMARY KEY,
        menu_item_id TEXT NOT NULL,
        name TEXT NOT NULL,
        name_ur TEXT NOT NULL DEFAULT '',
        price_pkr INTEGER NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (menu_item_id) REFERENCES menu_items(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        credit_balance_pkr INTEGER NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE orders (
        id TEXT PRIMARY KEY,
        daily_order_no INTEGER NOT NULL,
        order_type TEXT NOT NULL,
        status TEXT NOT NULL,
        subtotal_pkr INTEGER NOT NULL,
        discount_pkr INTEGER NOT NULL DEFAULT 0,
        tax_pkr INTEGER NOT NULL DEFAULT 0,
        total_pkr INTEGER NOT NULL,
        customer_id TEXT,
        staff_id TEXT,
        staff_name TEXT,
        commission_pkr INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE order_items (
        id TEXT PRIMARY KEY,
        order_id TEXT NOT NULL,
        menu_item_id TEXT NOT NULL,
        item_name TEXT NOT NULL,
        item_name_ur TEXT NOT NULL DEFAULT '',
        variant_name TEXT,
        variant_name_ur TEXT NOT NULL DEFAULT '',
        unit_price_pkr INTEGER NOT NULL,
        qty INTEGER NOT NULL,
        line_total_pkr INTEGER NOT NULL,
        FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE payments (
        id TEXT PRIMARY KEY,
        order_id TEXT NOT NULL,
        method TEXT NOT NULL,
        digital_channel TEXT,
        amount_pkr INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE credit_ledger (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        order_id TEXT,
        entry_type TEXT NOT NULL,
        amount_pkr INTEGER NOT NULL,
        balance_after_pkr INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE,
        FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_outbox (
        id TEXT PRIMARY KEY,
        table_name TEXT NOT NULL,
        record_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        shop_name TEXT NOT NULL,
        shop_address TEXT NOT NULL,
        shop_phone TEXT NOT NULL,
        receipt_footer TEXT NOT NULL,
        tax_percent REAL NOT NULL DEFAULT 0,
        track_inventory_enabled INTEGER NOT NULL DEFAULT 0,
        manager_pin TEXT NOT NULL DEFAULT '1234',
        default_kot_language TEXT NOT NULL DEFAULT 'ur',
        supabase_url TEXT NOT NULL DEFAULT '',
        supabase_anon_key TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.insert('app_settings', const AppSettings().toMap());
    await _createV2Tables(db);
    await _createV3Tables(db);
  }

  Future<void> seedSampleMenuIfEmpty() async {
    final db = await database;
    final count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM categories'),
        ) ??
        0;
    if (count > 0) return;
    await _seedMadinaIntoDb(db);
  }

  Future<void> loadMadinaWeeklyMenu() async {
    final db = await database;
    await _seedMadinaIntoDb(db, removeOthers: true);
  }

  Future<void> _seedMadinaIntoDb(
    Database db, {
    bool removeOthers = false,
  }) async {
    final now = DateTime.now();
    final madinaCats = MadinaMenuData.categories(now);
    final madinaItems = MadinaMenuData.items(now);
    final validCatIds = madinaCats.map((c) => c.id).toSet();
    final validItemIds = madinaItems.map((i) => i.id).toSet();
    final validVarIds =
        madinaItems.expand((i) => i.variants.map((v) => v.id)).toSet();

    await db.transaction((txn) async {
      if (removeOthers) {
        final existingVars = await txn.query('item_variants', columns: ['id']);
        for (final row in existingVars) {
          final id = row['id'] as String;
          if (!validVarIds.contains(id)) {
            await txn.delete('item_variants', where: 'id = ?', whereArgs: [id]);
            await _enqueueOutbox(
              txn,
              tableName: 'item_variants',
              recordId: id,
              operation: 'delete',
              payload: {'id': id},
            );
          }
        }
        final existingItems = await txn.query('menu_items', columns: ['id']);
        for (final row in existingItems) {
          final id = row['id'] as String;
          if (!validItemIds.contains(id)) {
            await txn.delete('menu_items', where: 'id = ?', whereArgs: [id]);
            await _enqueueOutbox(
              txn,
              tableName: 'menu_items',
              recordId: id,
              operation: 'delete',
              payload: {'id': id},
            );
          }
        }
        final existingCats = await txn.query('categories', columns: ['id']);
        for (final row in existingCats) {
          final id = row['id'] as String;
          if (!validCatIds.contains(id)) {
            await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
            await _enqueueOutbox(
              txn,
              tableName: 'categories',
              recordId: id,
              operation: 'delete',
              payload: {'id': id},
            );
          }
        }
      }

      for (final c in madinaCats) {
        await txn.insert(
          'categories',
          c.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await _enqueueOutbox(
          txn,
          tableName: 'categories',
          recordId: c.id,
          operation: 'upsert',
          payload: c.toCloudJson(),
        );
      }
      for (final item in madinaItems) {
        await txn.insert(
          'menu_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await _enqueueOutbox(
          txn,
          tableName: 'menu_items',
          recordId: item.id,
          operation: 'upsert',
          payload: item.toCloudJson(),
        );
        await txn.delete(
          'item_variants',
          where: 'menu_item_id = ?',
          whereArgs: [item.id],
        );
        for (final v in item.variants) {
          await txn.insert(
            'item_variants',
            v.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          await _enqueueOutbox(
            txn,
            tableName: 'item_variants',
            recordId: v.id,
            operation: 'upsert',
            payload: v.toCloudJson(),
          );
        }
      }
    });
  }

  Future<void> _enqueueOutbox(
    DatabaseExecutor txn, {
    required String tableName,
    required String recordId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    await txn.insert('sync_outbox', {
      'id': _uuid.v4(),
      'table_name': tableName,
      'record_id': recordId,
      'operation': operation,
      'payload_json': jsonEncode(payload),
      'status': 'pending',
      'retry_count': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  // ---------------- SETTINGS ----------------

  Future<AppSettings> getSettings() async {
    final db = await database;
    final rows = await db.query('app_settings', where: 'id = 1');
    if (rows.isEmpty) return const AppSettings();
    return AppSettings.fromMap(rows.first);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    await db.insert(
      'app_settings',
      settings.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------------- MENU ----------------

  Future<List<Category>> getCategories({bool activeOnly = false}) async {
    final db = await database;
    final rows = await db.query(
      'categories',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(Category.fromMap).toList();
  }

  Future<void> saveCategory(Category category) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'categories',
        category.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueueOutbox(
        txn,
        tableName: 'categories',
        recordId: category.id,
        operation: 'upsert',
        payload: category.toCloudJson(),
      );
    });
  }

  Future<void> deleteCategory(String categoryId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('categories', where: 'id = ?', whereArgs: [categoryId]);
      await _enqueueOutbox(
        txn,
        tableName: 'categories',
        recordId: categoryId,
        operation: 'delete',
        payload: {'id': categoryId},
      );
    });
  }

  Future<List<MenuItem>> getMenuItems({String? categoryId}) async {
    final db = await database;
    final itemRows = await db.query(
      'menu_items',
      where: categoryId != null ? 'category_id = ?' : null,
      whereArgs: categoryId != null ? [categoryId] : null,
      orderBy: 'name ASC',
    );
    final variantRows = await db.query('item_variants', orderBy: 'price_pkr ASC');
    final variantsByItem = <String, List<ItemVariant>>{};
    for (final row in variantRows) {
      final variant = ItemVariant.fromMap(row);
      variantsByItem.putIfAbsent(variant.menuItemId, () => []).add(variant);
    }
    return itemRows
        .map((row) => MenuItem.fromMap(
              row,
              variants: variantsByItem[row['id'] as String] ?? const [],
            ))
        .toList();
  }

  Future<void> saveMenuItem(MenuItem item) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'menu_items',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueueOutbox(
        txn,
        tableName: 'menu_items',
        recordId: item.id,
        operation: 'upsert',
        payload: item.toCloudJson(),
      );

      await txn.delete(
        'item_variants',
        where: 'menu_item_id = ?',
        whereArgs: [item.id],
      );
      for (final variant in item.variants) {
        await txn.insert(
          'item_variants',
          variant.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await _enqueueOutbox(
          txn,
          tableName: 'item_variants',
          recordId: variant.id,
          operation: 'upsert',
          payload: variant.toCloudJson(),
        );
      }
    });
  }

  Future<void> toggleItemAvailability(String itemId, bool isAvailable) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.update(
        'menu_items',
        {'is_available': isAvailable ? 1 : 0, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [itemId],
      );
      final rows =
          await txn.query('menu_items', where: 'id = ?', whereArgs: [itemId]);
      if (rows.isNotEmpty) {
        final item = MenuItem.fromMap(rows.first);
        await _enqueueOutbox(
          txn,
          tableName: 'menu_items',
          recordId: item.id,
          operation: 'upsert',
          payload: item.toCloudJson(),
        );
      }
    });
  }

  Future<void> deleteMenuItem(String itemId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('menu_items', where: 'id = ?', whereArgs: [itemId]);
      await _enqueueOutbox(
        txn,
        tableName: 'menu_items',
        recordId: itemId,
        operation: 'delete',
        payload: {'id': itemId},
      );
    });
  }

  // ---------------- CUSTOMERS & KHATA ----------------

  Future<List<Customer>> getCustomers({String query = ''}) async {
    final db = await database;
    final trimmed = query.trim();
    final rows = await db.query(
      'customers',
      where: trimmed.isEmpty ? null : 'name LIKE ? OR phone LIKE ?',
      whereArgs: trimmed.isEmpty ? null : ['%$trimmed%', '%$trimmed%'],
      orderBy: 'credit_balance_pkr DESC, name ASC',
    );
    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer?> getCustomerById(String id) async {
    final db = await database;
    final rows = await db.query('customers', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Customer.fromMap(rows.first);
  }

  Future<Customer> saveCustomer(Customer customer) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'customers',
        customer.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueueOutbox(
        txn,
        tableName: 'customers',
        recordId: customer.id,
        operation: 'upsert',
        payload: customer.toCloudJson(),
      );
    });
    return customer;
  }

  Future<List<CreditLedgerEntry>> getCustomerLedger(String customerId) async {
    final db = await database;
    final rows = await db.query(
      'credit_ledger',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'created_at DESC',
    );
    return rows.map(CreditLedgerEntry.fromMap).toList();
  }

  Future<CreditLedgerEntry> receiveCreditPayment({
    required String customerId,
    required int amountPkr,
    required PaymentMethod viaMethod,
    DigitalChannel? digitalChannel,
    String note = '',
  }) async {
    if (amountPkr <= 0) {
      throw ArgumentError('Payment amount must be positive');
    }
    if (viaMethod == PaymentMethod.credit) {
      throw ArgumentError('Cannot pay credit with credit');
    }

    final db = await database;
    late CreditLedgerEntry createdEntry;

    await db.transaction((txn) async {
      final custRows = await txn.query(
        'customers',
        where: 'id = ?',
        whereArgs: [customerId],
      );
      if (custRows.isEmpty) {
        throw StateError('Customer not found');
      }
      final customer = Customer.fromMap(custRows.first);
      final newBalance = customer.creditBalancePkr - amountPkr;
      final now = DateTime.now();

      await txn.update(
        'customers',
        {
          'credit_balance_pkr': newBalance,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [customerId],
      );

      final channelLabel =
          digitalChannel != null ? ' (${digitalChannel.label})' : '';
      final fullNote = note.trim().isEmpty
          ? '${viaMethod.label}$channelLabel'
          : '${viaMethod.label}$channelLabel - ${note.trim()}';

      createdEntry = CreditLedgerEntry(
        id: _uuid.v4(),
        customerId: customerId,
        entryType: CreditEntryType.payment,
        amountPkr: amountPkr,
        balanceAfterPkr: newBalance,
        note: fullNote,
        createdAt: now,
      );

      await txn.insert('credit_ledger', createdEntry.toMap());
      await _enqueueOutbox(
        txn,
        tableName: 'customers',
        recordId: customerId,
        operation: 'upsert',
        payload: Customer(
          id: customer.id,
          name: customer.name,
          phone: customer.phone,
          creditBalancePkr: newBalance,
          notes: customer.notes,
          updatedAt: now,
        ).toCloudJson(),
      );
      await _enqueueOutbox(
        txn,
        tableName: 'credit_ledger',
        recordId: createdEntry.id,
        operation: 'upsert',
        payload: createdEntry.toMap(),
      );
    });

    return createdEntry;
  }

  // ---------------- ORDERS ----------------

  Future<int> _nextDailyOrderNo(DatabaseExecutor txn, DateTime now) async {
    final dayStart = DateTime(now.year, now.month, now.day).toIso8601String();
    final dayEnd =
        DateTime(now.year, now.month, now.day, 23, 59, 59, 999).toIso8601String();
    final maxVal = Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT MAX(daily_order_no) FROM orders WHERE created_at >= ? AND created_at <= ?',
            [dayStart, dayEnd],
          ),
        ) ??
        0;
    return maxVal + 1;
  }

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
    if (lines.isEmpty) {
      throw ArgumentError('Cannot create an empty order');
    }

    final subtotal = lines.fold<int>(0, (sum, l) => sum + l.lineTotalPkr);
    final clampedDiscount = discountPkr.clamp(0, subtotal);
    final taxable = subtotal - clampedDiscount;
    final taxPkr = (taxable * (taxPercent / 100)).round();
    final totalPkr = taxable + taxPkr;
    final commissionPkr = (staffMember != null &&
            staffMember.payType == StaffPayType.commission &&
            staffMember.commissionPercent > 0)
        ? (totalPkr * (staffMember.commissionPercent / 100)).round()
        : 0;

    if (status == OrderStatus.completed) {
      final paidSum = payments.fold<int>(0, (sum, p) => sum + p.amountPkr);
      if (paidSum != totalPkr) {
        throw ArgumentError(
          'Payment sum ($paidSum) must equal order total ($totalPkr)',
        );
      }
      final hasCredit = payments.any((p) => p.method == PaymentMethod.credit);
      if (hasCredit && (customerId == null || customerId.isEmpty)) {
        throw ArgumentError('Customer is required for Credit (Khata) payment');
      }
    }

    final db = await database;
    late String createdOrderId;

    await db.transaction((txn) async {
      final now = DateTime.now();
      final orderId = _uuid.v4();
      createdOrderId = orderId;
      final dailyNo = await _nextDailyOrderNo(txn, now);

      final orderRow = {
        'id': orderId,
        'daily_order_no': dailyNo,
        'order_type': orderType.dbValue,
        'status': status.dbValue,
        'subtotal_pkr': subtotal,
        'discount_pkr': clampedDiscount,
        'tax_pkr': taxPkr,
        'total_pkr': totalPkr,
        'customer_id': customerId,
        'staff_id': staffMember?.id,
        'staff_name': staffMember?.name,
        'commission_pkr': commissionPkr,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };
      await txn.insert('orders', orderRow);
      await _enqueueOutbox(
        txn,
        tableName: 'orders',
        recordId: orderId,
        operation: 'upsert',
        payload: orderRow,
      );

      for (final line in lines) {
        final itemRecord = OrderItemRecord(
          id: _uuid.v4(),
          orderId: orderId,
          menuItemId: line.menuItemId,
          itemName: line.itemName,
          itemNameUr: line.itemNameUr,
          variantName: line.variantName,
          variantNameUr: line.variantNameUr,
          unitPricePkr: line.unitPricePkr,
          qty: line.qty,
          lineTotalPkr: line.lineTotalPkr,
        );
        await txn.insert('order_items', itemRecord.toMap());
        await _enqueueOutbox(
          txn,
          tableName: 'order_items',
          recordId: itemRecord.id,
          operation: 'upsert',
          payload: itemRecord.toMap(),
        );
      }

      if (status == OrderStatus.completed) {
        await _recordPaymentsAndCredit(
          txn,
          orderId: orderId,
          dailyOrderNo: dailyNo,
          customerId: customerId,
          payments: payments,
          now: now,
        );
      }
    });

    return (await getOrderById(createdOrderId))!;
  }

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
    if (existing.status != OrderStatus.parked) {
      throw StateError('Only parked orders can be completed');
    }

    final subtotal = existing.subtotalPkr;
    final clampedDiscount = discountPkr.clamp(0, subtotal);
    final taxable = subtotal - clampedDiscount;
    final taxPkr = (taxable * (taxPercent / 100)).round();
    final totalPkr = taxable + taxPkr;
    final commissionPkr = (staffMember != null &&
            staffMember.payType == StaffPayType.commission &&
            staffMember.commissionPercent > 0)
        ? (totalPkr * (staffMember.commissionPercent / 100)).round()
        : 0;

    final paidSum = payments.fold<int>(0, (sum, p) => sum + p.amountPkr);
    if (paidSum != totalPkr) {
      throw ArgumentError(
        'Payment sum ($paidSum) must equal order total ($totalPkr)',
      );
    }
    final hasCredit = payments.any((p) => p.method == PaymentMethod.credit);
    if (hasCredit && (customerId == null || customerId.isEmpty)) {
      throw ArgumentError('Customer is required for Credit (Khata) payment');
    }

    final db = await database;
    await db.transaction((txn) async {
      final now = DateTime.now();
      final updatedOrder = {
        'order_type': orderType.dbValue,
        'status': OrderStatus.completed.dbValue,
        'discount_pkr': clampedDiscount,
        'tax_pkr': taxPkr,
        'total_pkr': totalPkr,
        'customer_id': customerId,
        'staff_id': staffMember?.id ?? existing.staffId,
        'staff_name': staffMember?.name ?? existing.staffName,
        'commission_pkr': staffMember != null ? commissionPkr : existing.commissionPkr,
        'updated_at': now.toIso8601String(),
      };
      await txn.update(
        'orders',
        updatedOrder,
        where: 'id = ?',
        whereArgs: [orderId],
      );

      final rows =
          await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
      await _enqueueOutbox(
        txn,
        tableName: 'orders',
        recordId: orderId,
        operation: 'upsert',
        payload: rows.first,
      );

      await _recordPaymentsAndCredit(
        txn,
        orderId: orderId,
        dailyOrderNo: existing.dailyOrderNo,
        customerId: customerId,
        payments: payments,
        now: now,
      );
    });

    return (await getOrderById(orderId))!;
  }

  Future<void> _recordPaymentsAndCredit(
    DatabaseExecutor txn, {
    required String orderId,
    required int dailyOrderNo,
    required String? customerId,
    required List<OrderPaymentInput> payments,
    required DateTime now,
  }) async {
    int creditTotal = 0;
    for (final pInput in payments) {
      if (pInput.amountPkr <= 0) continue;
      final payment = PaymentRecord(
        id: _uuid.v4(),
        orderId: orderId,
        method: pInput.method,
        digitalChannel: pInput.digitalChannel,
        amountPkr: pInput.amountPkr,
        createdAt: now,
      );
      await txn.insert('payments', payment.toMap());
      await _enqueueOutbox(
        txn,
        tableName: 'payments',
        recordId: payment.id,
        operation: 'upsert',
        payload: payment.toMap(),
      );
      if (pInput.method == PaymentMethod.credit) {
        creditTotal += pInput.amountPkr;
      }
    }

    if (creditTotal > 0 && customerId != null) {
      final custRows = await txn.query(
        'customers',
        where: 'id = ?',
        whereArgs: [customerId],
      );
      if (custRows.isEmpty) throw StateError('Customer not found');
      final customer = Customer.fromMap(custRows.first);
      final newBalance = customer.creditBalancePkr + creditTotal;

      await txn.update(
        'customers',
        {
          'credit_balance_pkr': newBalance,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [customerId],
      );

      final ledger = CreditLedgerEntry(
        id: _uuid.v4(),
        customerId: customerId,
        orderId: orderId,
        entryType: CreditEntryType.charge,
        amountPkr: creditTotal,
        balanceAfterPkr: newBalance,
        note: 'Order #${dailyOrderNo.toString().padLeft(3, '0')}',
        createdAt: now,
      );
      await txn.insert('credit_ledger', ledger.toMap());

      await _enqueueOutbox(
        txn,
        tableName: 'customers',
        recordId: customerId,
        operation: 'upsert',
        payload: Customer(
          id: customer.id,
          name: customer.name,
          phone: customer.phone,
          creditBalancePkr: newBalance,
          notes: customer.notes,
          updatedAt: now,
        ).toCloudJson(),
      );
      await _enqueueOutbox(
        txn,
        tableName: 'credit_ledger',
        recordId: ledger.id,
        operation: 'upsert',
        payload: ledger.toMap(),
      );
    }
  }

  Future<void> voidOrder(String orderId) async {
    final existing = await getOrderById(orderId);
    if (existing == null) return;
    if (existing.status == OrderStatus.voided) return;

    final db = await database;
    await db.transaction((txn) async {
      final now = DateTime.now();
      await txn.update(
        'orders',
        {
          'status': OrderStatus.voided.dbValue,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
      final rows =
          await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
      await _enqueueOutbox(
        txn,
        tableName: 'orders',
        recordId: orderId,
        operation: 'upsert',
        payload: rows.first,
      );

      final creditAmount = existing.payments
          .where((p) => p.method == PaymentMethod.credit)
          .fold<int>(0, (sum, p) => sum + p.amountPkr);

      if (creditAmount > 0 && existing.customerId != null) {
        final custRows = await txn.query(
          'customers',
          where: 'id = ?',
          whereArgs: [existing.customerId],
        );
        if (custRows.isNotEmpty) {
          final customer = Customer.fromMap(custRows.first);
          final newBalance = customer.creditBalancePkr - creditAmount;
          await txn.update(
            'customers',
            {
              'credit_balance_pkr': newBalance,
              'updated_at': now.toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [customer.id],
          );

          final reversal = CreditLedgerEntry(
            id: _uuid.v4(),
            customerId: customer.id,
            orderId: orderId,
            entryType: CreditEntryType.voidReversal,
            amountPkr: creditAmount,
            balanceAfterPkr: newBalance,
            note: 'Voided Order ${existing.formattedOrderNo}',
            createdAt: now,
          );
          await txn.insert('credit_ledger', reversal.toMap());

          await _enqueueOutbox(
            txn,
            tableName: 'customers',
            recordId: customer.id,
            operation: 'upsert',
            payload: Customer(
              id: customer.id,
              name: customer.name,
              phone: customer.phone,
              creditBalancePkr: newBalance,
              notes: customer.notes,
              updatedAt: now,
            ).toCloudJson(),
          );
          await _enqueueOutbox(
            txn,
            tableName: 'credit_ledger',
            recordId: reversal.id,
            operation: 'upsert',
            payload: reversal.toMap(),
          );
        }
      }
    });
  }

  Future<OrderDetails?> getOrderById(String orderId) async {
    final db = await database;
    final orderRows =
        await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
    if (orderRows.isEmpty) return null;
    return _hydrateOrder(db, orderRows.first);
  }

  Future<List<OrderDetails>> getOrders({
    OrderStatus? status,
    int limit = 100,
  }) async {
    final db = await database;
    final rows = await db.query(
      'orders',
      where: status != null ? 'status = ?' : null,
      whereArgs: status != null ? [status.dbValue] : null,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    final results = <OrderDetails>[];
    for (final row in rows) {
      results.add(await _hydrateOrder(db, row));
    }
    return results;
  }

  Future<OrderDetails> _hydrateOrder(
    Database db,
    Map<String, dynamic> row,
  ) async {
    final orderId = row['id'] as String;
    final itemRows = await db.query(
      'order_items',
      where: 'order_id = ?',
      whereArgs: [orderId],
    );
    final paymentRows = await db.query(
      'payments',
      where: 'order_id = ?',
      whereArgs: [orderId],
    );
    String? customerName;
    final custId = row['customer_id'] as String?;
    if (custId != null) {
      final custRows = await db.query(
        'customers',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [custId],
      );
      if (custRows.isNotEmpty) {
        customerName = custRows.first['name'] as String?;
      }
    }

    return OrderDetails(
      id: orderId,
      dailyOrderNo: (row['daily_order_no'] as num).toInt(),
      orderType: OrderType.fromDb(row['order_type'] as String),
      status: OrderStatus.fromDb(row['status'] as String),
      subtotalPkr: (row['subtotal_pkr'] as num).toInt(),
      discountPkr: (row['discount_pkr'] as num).toInt(),
      taxPkr: (row['tax_pkr'] as num).toInt(),
      totalPkr: (row['total_pkr'] as num).toInt(),
      customerId: custId,
      customerName: customerName,
      staffId: row['staff_id'] as String?,
      staffName: row['staff_name'] as String?,
      commissionPkr: (row['commission_pkr'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      items: itemRows.map(OrderItemRecord.fromMap).toList(),
      payments: paymentRows.map(PaymentRecord.fromMap).toList(),
    );
  }

  // ---------------- REPORTS & BACKUP ----------------

  Future<DailySummary> getDailySummary(DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day).toIso8601String();
    final end =
        DateTime(date.year, date.month, date.day, 23, 59, 59, 999).toIso8601String();

    final orderRows = await db.query(
      'orders',
      where: 'created_at >= ? AND created_at <= ?',
      whereArgs: [start, end],
    );

    int completedOrders = 0;
    int voidedOrders = 0;
    int grossSales = 0;
    int totalDiscount = 0;
    int totalTax = 0;
    int netSales = 0;
    int commissionEarned = 0;
    final completedOrderIds = <String>[];

    for (final row in orderRows) {
      final status = OrderStatus.fromDb(row['status'] as String);
      if (status == OrderStatus.completed) {
        completedOrders++;
        grossSales += (row['subtotal_pkr'] as num).toInt();
        totalDiscount += (row['discount_pkr'] as num).toInt();
        totalTax += (row['tax_pkr'] as num).toInt();
        netSales += (row['total_pkr'] as num).toInt();
        commissionEarned += (row['commission_pkr'] as num?)?.toInt() ?? 0;
        completedOrderIds.add(row['id'] as String);
      } else if (status == OrderStatus.voided) {
        voidedOrders++;
      }
    }

    int cashSales = 0;
    int digitalSales = 0;
    int creditIssued = 0;

    if (completedOrderIds.isNotEmpty) {
      final placeholders = List.filled(completedOrderIds.length, '?').join(',');
      final payRows = await db.rawQuery(
        'SELECT method, SUM(amount_pkr) as total FROM payments WHERE order_id IN ($placeholders) GROUP BY method',
        completedOrderIds,
      );
      for (final row in payRows) {
        final method = PaymentMethod.fromDb(row['method'] as String);
        final total = (row['total'] as num?)?.toInt() ?? 0;
        switch (method) {
          case PaymentMethod.cash:
            cashSales += total;
          case PaymentMethod.digital:
            digitalSales += total;
          case PaymentMethod.credit:
            creditIssued += total;
        }
      }
    }

    final creditPaymentRows = await db.query(
      'credit_ledger',
      where: 'entry_type = ? AND created_at >= ? AND created_at <= ?',
      whereArgs: [CreditEntryType.payment.dbValue, start, end],
    );
    int creditCollectedCash = 0;
    int creditCollectedDigital = 0;
    for (final row in creditPaymentRows) {
      final amount = (row['amount_pkr'] as num).toInt();
      final note = (row['note'] as String? ?? '').toLowerCase();
      if (note.startsWith('digital')) {
        creditCollectedDigital += amount;
      } else {
        creditCollectedCash += amount;
      }
    }

    final cashEntryRows = await db.query(
      'cash_entries',
      where: 'created_at >= ? AND created_at <= ?',
      whereArgs: [start, end],
    );
    int expensesPkr = 0;
    int cashoutsPkr = 0;
    int ownerCashInPkr = 0;
    int staffPayoutsPkr = 0;
    for (final row in cashEntryRows) {
      final amount = (row['amount_pkr'] as num).toInt();
      switch (CashEntryType.fromDb(row['entry_type'] as String)) {
        case CashEntryType.expense:
          expensesPkr += amount;
        case CashEntryType.cashout:
          cashoutsPkr += amount;
        case CashEntryType.ownerCashIn:
          ownerCashInPkr += amount;
        case CashEntryType.staffPayout:
          staffPayoutsPkr += amount;
      }
    }

    return DailySummary(
      date: date,
      completedOrders: completedOrders,
      voidedOrders: voidedOrders,
      grossSalesPkr: grossSales,
      totalDiscountPkr: totalDiscount,
      totalTaxPkr: totalTax,
      netSalesPkr: netSales,
      cashSalesPkr: cashSales,
      digitalSalesPkr: digitalSales,
      creditIssuedPkr: creditIssued,
      creditCollectedCashPkr: creditCollectedCash,
      creditCollectedDigitalPkr: creditCollectedDigital,
      expensesPkr: expensesPkr,
      cashoutsPkr: cashoutsPkr,
      ownerCashInPkr: ownerCashInPkr,
      staffPayoutsPkr: staffPayoutsPkr,
      commissionEarnedPkr: commissionEarned,
    );
  }

  // ---------------- STAFF, COMMISSION, EXPENSES & CASHOUTS ----------------

  Future<List<StaffMember>> getStaffMembers({bool activeOnly = false}) async {
    final db = await database;
    final rows = await db.query(
      'staff_members',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'name ASC',
    );
    return rows.map(StaffMember.fromMap).toList();
  }

  Future<void> saveStaffMember(StaffMember staff) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'staff_members',
        staff.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueueOutbox(
        txn,
        tableName: 'staff_members',
        recordId: staff.id,
        operation: 'upsert',
        payload: staff.toCloudJson(),
      );
    });
  }

  Future<void> deleteStaffMember(String staffId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('staff_members', where: 'id = ?', whereArgs: [staffId]);
      await _enqueueOutbox(
        txn,
        tableName: 'staff_members',
        recordId: staffId,
        operation: 'delete',
        payload: {'id': staffId},
      );
    });
  }

  Future<int> getStaffCommissionEarned(String staffId) async {
    final db = await database;
    final val = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT COALESCE(SUM(commission_pkr), 0) FROM orders WHERE staff_id = ? AND status = 'completed'",
        [staffId],
      ),
    );
    return val ?? 0;
  }

  Future<int> getStaffTotalPaid(String staffId) async {
    final db = await database;
    final val = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT COALESCE(SUM(amount_pkr), 0) FROM cash_entries WHERE staff_id = ? AND entry_type = 'staff_payout'",
        [staffId],
      ),
    );
    return val ?? 0;
  }

  Future<List<CashEntry>> getCashEntries({
    CashEntryType? type,
    int limit = 200,
  }) async {
    final db = await database;
    final rows = await db.query(
      'cash_entries',
      where: type != null ? 'entry_type = ?' : null,
      whereArgs: type != null ? [type.dbValue] : null,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(CashEntry.fromMap).toList();
  }

  Future<CashEntry> addCashEntry({
    required CashEntryType entryType,
    required int amountPkr,
    String category = '',
    String? staffId,
    String? staffName,
    String note = '',
  }) async {
    if (amountPkr <= 0) {
      throw ArgumentError('Amount must be positive');
    }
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
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('cash_entries', entry.toMap());
      await _enqueueOutbox(
        txn,
        tableName: 'cash_entries',
        recordId: entry.id,
        operation: 'upsert',
        payload: entry.toMap(),
      );
    });
    return entry;
  }

  Future<void> deleteCashEntry(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('cash_entries', where: 'id = ?', whereArgs: [id]);
      await _enqueueOutbox(
        txn,
        tableName: 'cash_entries',
        recordId: id,
        operation: 'delete',
        payload: {'id': id},
      );
    });
  }

  Future<String> exportBackupJson() async {
    final db = await database;
    final backup = {
      'exported_at': DateTime.now().toIso8601String(),
      'app_settings': await db.query('app_settings'),
      'categories': await db.query('categories'),
      'menu_items': await db.query('menu_items'),
      'item_variants': await db.query('item_variants'),
      'customers': await db.query('customers'),
      'orders': await db.query('orders'),
      'order_items': await db.query('order_items'),
      'payments': await db.query('payments'),
      'credit_ledger': await db.query('credit_ledger'),
      'staff_members': await db.query('staff_members'),
      'cash_entries': await db.query('cash_entries'),
    };
    return const JsonEncoder.withIndent('  ').convert(backup);
  }

  // ---------------- SYNC OUTBOX ----------------

  Future<int> getPendingOutboxCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM sync_outbox WHERE status != 'synced'",
          ),
        ) ??
        0;
  }

  Future<List<Map<String, dynamic>>> getPendingOutbox({int limit = 50}) async {
    final db = await database;
    return db.query(
      'sync_outbox',
      where: "status != 'synced'",
      orderBy: 'created_at ASC',
      limit: limit,
    );
  }

  Future<void> markOutboxSynced(String id) async {
    final db = await database;
    await db.update(
      'sync_outbox',
      {'status': 'synced'},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markOutboxFailed(String id) async {
    final db = await database;
    await db.rawUpdate(
      "UPDATE sync_outbox SET status = 'failed', retry_count = retry_count + 1 WHERE id = ?",
      [id],
    );
  }

  // ---------------- POS USERS (OWNER / MANAGER / CASHIER) ----------------

  Future<void> seedDefaultUsersIfEmpty() async {
    final db = await database;
    final count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM pos_users'),
        ) ??
        0;
    if (count > 0) return;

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

  Future<List<PosUser>> getPosUsers() async {
    final db = await database;
    final rows = await db.query('pos_users', orderBy: 'role ASC, username ASC');
    return rows.map(PosUser.fromMap).toList();
  }

  Future<void> savePosUser(PosUser user) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'pos_users',
        user.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueueOutbox(
        txn,
        tableName: 'pos_users',
        recordId: user.id,
        operation: 'upsert',
        payload: user.toCloudJson(),
      );
    });
  }

  Future<void> deletePosUser(String userId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('pos_users', where: 'id = ?', whereArgs: [userId]);
      await _enqueueOutbox(
        txn,
        tableName: 'pos_users',
        recordId: userId,
        operation: 'delete',
        payload: {'id': userId},
      );
    });
  }

  Future<PosUser?> authenticatePosUser(String username, String password) async {
    final db = await database;
    final rows = await db.query(
      'pos_users',
      where: 'LOWER(username) = ? AND password = ? AND is_active = 1',
      whereArgs: [username.trim().toLowerCase(), password],
    );
    if (rows.isEmpty) return null;
    return PosUser.fromMap(rows.first);
  }

  /// Applies a cloud snapshot into local SQLite without re-enqueuing outbox
  /// mutations, skipping any records that still have unsynced local changes.
  Future<void> applyCloudSnapshot({
    Map<String, dynamic>? shopDoc,
    required Map<String, List<Map<String, dynamic>>> collections,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final pendingRows = await txn.query(
        'sync_outbox',
        columns: ['table_name', 'record_id'],
        where: "status != 'synced'",
      );
      final pendingKeys = pendingRows
          .map((r) => '${r['table_name']}:${r['record_id']}')
          .toSet();

      if (shopDoc != null) {
        final curRows = await txn.query('app_settings', where: 'id = 1');
        final cur = curRows.isNotEmpty
            ? AppSettings.fromMap(curRows.first)
            : const AppSettings();
        final merged = cur.copyWith(
          shopName: (shopDoc['shop_name'] as String?)?.trim().isNotEmpty == true
              ? shopDoc['shop_name'] as String
              : cur.shopName,
          shopAddress: (shopDoc['shop_address'] as String?) ?? cur.shopAddress,
          shopPhone: (shopDoc['shop_phone'] as String?) ?? cur.shopPhone,
          receiptFooter:
              (shopDoc['receipt_footer'] as String?) ?? cur.receiptFooter,
          taxPercent:
              (shopDoc['tax_percent'] as num?)?.toDouble() ?? cur.taxPercent,
          trackInventoryEnabled:
              (shopDoc['track_inventory_enabled'] as bool?) ??
                  cur.trackInventoryEnabled,
          defaultKotLanguage: (shopDoc['default_kot_language'] as String?) ??
              cur.defaultKotLanguage,
          managerPin: (shopDoc['manager_pin'] as String?) ?? cur.managerPin,
        );
        await txn.insert(
          'app_settings',
          merged.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      int toIntBool(dynamic v, {int fallback = 1}) {
        if (v is bool) return v ? 1 : 0;
        if (v is num) return v != 0 ? 1 : 0;
        return fallback;
      }

      for (final entry in collections.entries) {
        final table = entry.key;
        for (final raw in entry.value) {
          final id = raw['id'] as String?;
          if (id == null || pendingKeys.contains('$table:$id')) continue;
          final row = Map<String, dynamic>.from(raw);
          if (row.containsKey('is_active')) {
            row['is_active'] = toIntBool(row['is_active']);
          }
          if (row.containsKey('is_available')) {
            row['is_available'] = toIntBool(row['is_available']);
          }
          if (row.containsKey('track_inventory')) {
            row['track_inventory'] =
                toIntBool(row['track_inventory'], fallback: 0);
          }
          await txn.insert(
            table,
            row,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }
}
