import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/bilingual_labels.dart';
import '../../utils/pkr_format.dart';
import '../../widgets/pos_dialogs.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key, required this.onResumeToCounter});

  final VoidCallback onResumeToCounter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(ordersProvider);
    final settings =
        ref.watch(settingsProvider).value ?? const AppSettings();

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: BilingualLabels.parkedOrdersTab),
              Tab(text: BilingualLabels.historyTab),
            ],
          ),
          Expanded(
            child: ordersAsync.when(
              data: (orders) {
                final parked = orders
                    .where((o) => o.status == OrderStatus.parked)
                    .toList();
                final history = orders
                    .where((o) => o.status != OrderStatus.parked)
                    .toList();
                return TabBarView(
                  children: [
                    _OrderListView(
                      orders: parked,
                      emptyText: 'No parked orders',
                      settings: settings,
                      onResume: (o) {
                        ref.read(cartProvider.notifier).loadParkedOrder(o);
                        onResumeToCounter();
                      },
                    ),
                    _OrderListView(
                      orders: history,
                      emptyText: 'No completed orders yet',
                      settings: settings,
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderListView extends ConsumerWidget {
  const _OrderListView({
    required this.orders,
    required this.emptyText,
    required this.settings,
    this.onResume,
  });

  final List<OrderDetails> orders;
  final String emptyText;
  final AppSettings settings;
  final void Function(OrderDetails)? onResume;

  Future<void> _reprintReceipt(
    BuildContext context,
    WidgetRef ref,
    OrderDetails order,
  ) async {
    final printer = ref.read(printerServiceProvider);
    final result = await printer.printLines(
      printer.buildCustomerReceiptLines(order, settings),
    );
    if (context.mounted) {
      await handlePrintResult(
        context,
        result,
        title: 'Receipt ${order.formattedOrderNo}',
      );
    }
  }

  Future<void> _reprintKot(
    BuildContext context,
    WidgetRef ref,
    OrderDetails order,
  ) async {
    final lang = await showDialog<KotLanguage>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Print KOT Language • کچن پرچی'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(KotLanguage.ur),
            child: const Text('اردو (Urdu KOT)', style: TextStyle(fontSize: 16)),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(KotLanguage.en),
            child: const Text('English KOT', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
    if (lang == null) return;
    final printer = ref.read(printerServiceProvider);
    final result = await printer.printKitchenTicket(
      order,
      isUrdu: lang == KotLanguage.ur,
    );
    if (context.mounted) {
      await handlePrintResult(
        context,
        result,
        title: 'KOT ${order.formattedOrderNo} (${lang.label})',
      );
    }
  }

  Future<void> _voidOrder(
    BuildContext context,
    WidgetRef ref,
    OrderDetails order,
  ) async {
    final ok = await promptManagerPin(
      context,
      expectedPin: settings.managerPin,
      title: 'Void Order ${order.formattedOrderNo}',
    );
    if (!ok) return;

    await ref.read(posDatabaseProvider).voidOrder(order.id);
    ref.read(dataRefreshTickProvider.notifier).bump();
    ref.read(syncServiceProvider).flushOutbox();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order ${order.formattedOrderNo} voided'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (orders.isEmpty) {
      return Center(child: Text(emptyText));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final order = orders[i];
        final isVoided = order.status == OrderStatus.voided;
        final isParked = order.status == OrderStatus.parked;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${order.formattedOrderNo}  •  ${order.orderType.bilingualLabel}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isVoided
                            ? Colors.red.shade100
                            : (isParked
                                ? Colors.orange.shade100
                                : Colors.green.shade100),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        order.status.dbValue.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isVoided
                              ? Colors.red.shade900
                              : (isParked
                                  ? Colors.orange.shade900
                                  : Colors.green.shade900),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatReceiptTime(order.createdAt)}  •  ${order.items.length} items  •  ${formatPkr(order.totalPkr)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (order.customerName != null)
                  Text(
                    'Customer: ${order.customerName}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (isParked && onResume != null)
                      FilledButton.tonal(
                        onPressed: () => onResume!(order),
                        child: const Text(BilingualLabels.resume),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _reprintReceipt(context, ref, order),
                      icon: const Icon(Icons.receipt_long, size: 16),
                      label: const Text(BilingualLabels.receipt),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _reprintKot(context, ref, order),
                      icon: const Icon(Icons.restaurant, size: 16),
                      label: const Text(BilingualLabels.kot),
                    ),
                    if (!isVoided)
                      TextButton(
                        onPressed: () => _voidOrder(context, ref, order),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                        ),
                        child: const Text(BilingualLabels.voidBtn),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
