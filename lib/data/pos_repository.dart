import '../models/pos_models.dart';

abstract class PosRepository {
  Future<void> close();
  Future<void> seedSampleMenuIfEmpty();
  Future<void> loadMadinaWeeklyMenu();

  Future<AppSettings> getSettings();
  Future<void> saveSettings(AppSettings settings);

  Future<List<Category>> getCategories({bool activeOnly = false});
  Future<void> saveCategory(Category category);
  Future<void> deleteCategory(String categoryId);

  Future<List<MenuItem>> getMenuItems({String? categoryId});
  Future<void> saveMenuItem(MenuItem item);
  Future<void> toggleItemAvailability(String itemId, bool isAvailable);
  Future<void> deleteMenuItem(String itemId);

  Future<List<Customer>> getCustomers({String query = ''});
  Future<Customer?> getCustomerById(String id);
  Future<Customer> saveCustomer(Customer customer);
  Future<List<CreditLedgerEntry>> getCustomerLedger(String customerId);
  Future<CreditLedgerEntry> receiveCreditPayment({
    required String customerId,
    required int amountPkr,
    required PaymentMethod viaMethod,
    DigitalChannel? digitalChannel,
    String note = '',
  });

  Future<OrderDetails> createOrder({
    required List<CartLine> lines,
    required OrderType orderType,
    required OrderStatus status,
    int discountPkr = 0,
    double taxPercent = 0,
    String? customerId,
    StaffMember? staffMember,
    List<OrderPaymentInput> payments = const [],
  });

  Future<OrderDetails> completeParkedOrder({
    required String orderId,
    required OrderType orderType,
    required int discountPkr,
    required double taxPercent,
    String? customerId,
    StaffMember? staffMember,
    required List<OrderPaymentInput> payments,
  });

  Future<void> voidOrder(String orderId);
  Future<OrderDetails?> getOrderById(String orderId);
  Future<List<OrderDetails>> getOrders({OrderStatus? status, int limit = 100});

  Future<DailySummary> getDailySummary(DateTime date);

  Future<List<StaffMember>> getStaffMembers({bool activeOnly = false});
  Future<void> saveStaffMember(StaffMember staff);
  Future<void> deleteStaffMember(String staffId);
  Future<int> getStaffCommissionEarned(String staffId);
  Future<int> getStaffTotalPaid(String staffId);

  Future<List<CashEntry>> getCashEntries({CashEntryType? type, int limit = 200});
  Future<CashEntry> addCashEntry({
    required CashEntryType entryType,
    required int amountPkr,
    String category = '',
    String? staffId,
    String? staffName,
    String note = '',
  });
  Future<void> deleteCashEntry(String id);

  Future<String> exportBackupJson();
  Future<int> getPendingOutboxCount();

  Future<void> seedDefaultUsersIfEmpty();
  Future<List<PosUser>> getPosUsers();
  Future<void> savePosUser(PosUser user);
  Future<void> deletePosUser(String userId);
  Future<PosUser?> authenticatePosUser(String username, String password);
}
