import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/bilingual_labels.dart';
import '../../utils/pkr_format.dart';
import '../../widgets/pos_dialogs.dart';

class KhataScreen extends ConsumerStatefulWidget {
  const KhataScreen({super.key});

  @override
  ConsumerState<KhataScreen> createState() => _KhataScreenState();
}

class _KhataScreenState extends ConsumerState<KhataScreen> {
  String _search = '';

  Future<void> _addCustomerDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Khata Customer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final customer = Customer(
                id: const Uuid().v4(),
                name: name,
                phone: phoneCtrl.text.trim(),
                notes: notesCtrl.text.trim(),
                updatedAt: DateTime.now(),
              );
              await ref.read(posDatabaseProvider).saveCustomer(customer);
              ref.read(dataRefreshTickProvider.notifier).bump();
              ref.read(syncServiceProvider).flushOutbox();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _openCustomerLedger(Customer customer) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomerLedgerSheet(customerId: customer.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customersProvider);

    return Column(
      children: [
        customersAsync.when(
          data: (customers) {
            final totalCredit = customers.fold<int>(
              0,
              (sum, c) => sum + c.creditBalancePkr,
            );
            final filtered = customers
                .where((c) =>
                    c.name.toLowerCase().contains(_search.toLowerCase()) ||
                    c.phone.contains(_search))
                .toList();

            return Expanded(
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              BilingualLabels.totalReceivable,
                              style: TextStyle(fontSize: 12),
                            ),
                            Text(
                              formatPkr(totalCredit),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        FilledButton.icon(
                          onPressed: _addCustomerDialog,
                          icon: const Icon(Icons.person_add),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Search customer name or phone...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('No customers yet'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(12),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (ctx, i) {
                              final c = filtered[i];
                              return Card(
                                child: ListTile(
                                  title: Text(
                                    c.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: c.phone.isNotEmpty
                                      ? Text(c.phone)
                                      : null,
                                  trailing: Text(
                                    formatPkr(c.creditBalancePkr),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: c.creditBalancePkr > 0
                                          ? Colors.red.shade700
                                          : Colors.green.shade700,
                                    ),
                                  ),
                                  onTap: () => _openCustomerLedger(c),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
          loading: () => const Expanded(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Expanded(child: Center(child: Text('Error: $e'))),
        ),
      ],
    );
  }
}

class _CustomerLedgerSheet extends ConsumerStatefulWidget {
  const _CustomerLedgerSheet({required this.customerId});
  final String customerId;

  @override
  ConsumerState<_CustomerLedgerSheet> createState() =>
      _CustomerLedgerSheetState();
}

class _CustomerLedgerSheetState extends ConsumerState<_CustomerLedgerSheet> {
  Future<void> _receivePayment(Customer customer) async {
    final amountCtrl = TextEditingController(
      text: customer.creditBalancePkr > 0
          ? '${customer.creditBalancePkr}'
          : '',
    );
    final noteCtrl = TextEditingController();
    PaymentMethod method = PaymentMethod.cash;
    DigitalChannel channel = DigitalChannel.easypaisa;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Receive Payment: ${customer.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Amount (PKR) *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<PaymentMethod>(
                segments: const [
                  ButtonSegment(
                    value: PaymentMethod.cash,
                    label: Text('Cash'),
                  ),
                  ButtonSegment(
                    value: PaymentMethod.digital,
                    label: Text('Digital'),
                  ),
                ],
                selected: {method},
                onSelectionChanged: (s) => setState(() => method = s.first),
              ),
              if (method == PaymentMethod.digital) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<DigitalChannel>(
                  initialValue: channel,
                  decoration: const InputDecoration(
                    labelText: 'Channel',
                    border: OutlineInputBorder(),
                  ),
                  items: DigitalChannel.values
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => channel = v);
                  },
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save & Print'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;

    final db = ref.read(posDatabaseProvider);
    final prevBalance = customer.creditBalancePkr;
    final entry = await db.receiveCreditPayment(
      customerId: customer.id,
      amountPkr: amount,
      viaMethod: method,
      digitalChannel: method == PaymentMethod.digital ? channel : null,
      note: noteCtrl.text.trim(),
    );

    ref.read(dataRefreshTickProvider.notifier).bump();
    ref.read(syncServiceProvider).flushOutbox();

    final settings =
        ref.read(settingsProvider).value ?? const AppSettings();
    final printer = ref.read(printerServiceProvider);
    final printResult = await printer.printLines(
      printer.buildCreditPaymentReceiptLines(
        customer: customer,
        entry: entry,
        previousBalancePkr: prevBalance,
        settings: settings,
      ),
    );
    if (mounted) {
      setState(() {});
      await handlePrintResult(
        context,
        printResult,
        title: 'Khata Payment Receipt',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(posDatabaseProvider);
    ref.watch(dataRefreshTickProvider);

    return SafeArea(
      child: FutureBuilder(
        future: Future.wait([
          db.getCustomerById(widget.customerId),
          db.getCustomerLedger(widget.customerId),
        ]),
        builder: (ctx, snapshot) {
          if (!snapshot.hasData) {
            return const SizedBox(
              height: 240,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final customer = snapshot.data![0] as Customer?;
          final ledger = snapshot.data![1] as List<CreditLedgerEntry>;
          if (customer == null) {
            return const SizedBox(
              height: 180,
              child: Center(child: Text('Customer not found')),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (customer.phone.isNotEmpty) Text(customer.phone),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Balance', style: TextStyle(fontSize: 12)),
                        Text(
                          formatPkr(customer.creditBalancePkr),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: customer.creditBalancePkr > 0
                                ? Colors.red.shade700
                                : Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => _receivePayment(customer),
                  icon: const Icon(Icons.payments),
                  label: const Text(BilingualLabels.receivePayment),
                ),
                const Divider(height: 20),
                const Text(
                  BilingualLabels.transactionLedger,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ledger.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: Text('No transactions yet')),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: ledger.length,
                          itemBuilder: (_, i) {
                            final e = ledger[i];
                            final isCharge =
                                e.entryType == CreditEntryType.charge;
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${e.entryType.label}  •  ${e.note}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${formatReceiptTime(e.createdAt)}  |  Bal: ${formatPkr(e.balanceAfterPkr)}',
                              ),
                              trailing: Text(
                                '${isCharge ? '+' : '-'}${formatPkr(e.amountPkr)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isCharge
                                      ? Colors.red.shade700
                                      : Colors.green.shade700,
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
