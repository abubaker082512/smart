import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/bilingual_labels.dart';
import '../../utils/pkr_format.dart';
import '../../widgets/pos_dialogs.dart';

class CheckoutSheet extends ConsumerStatefulWidget {
  const CheckoutSheet({super.key, required this.settings});

  final AppSettings settings;

  @override
  ConsumerState<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<CheckoutSheet> {
  final _discountCtrl = TextEditingController(text: '0');
  bool _discountIsPercent = false;

  final _cashCtrl = TextEditingController();
  final _digitalCtrl = TextEditingController();
  final _creditCtrl = TextEditingController();
  DigitalChannel _digitalChannel = DigitalChannel.easypaisa;
  Customer? _selectedCustomer;
  StaffMember? _selectedOrderTaker;
  bool _printKot = true;
  late KotLanguage _kotLang;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _kotLang = KotLanguage.fromCode(widget.settings.defaultKotLanguage);
    final cart = ref.read(cartProvider);
    final total = _computeTotal(cart.subtotalPkr);
    _cashCtrl.text = total.toString();
  }

  @override
  void dispose() {
    _discountCtrl.dispose();
    _cashCtrl.dispose();
    _digitalCtrl.dispose();
    _creditCtrl.dispose();
    super.dispose();
  }

  int _computeDiscount(int subtotal) {
    final raw = int.tryParse(_discountCtrl.text.trim()) ?? 0;
    if (raw <= 0) return 0;
    if (_discountIsPercent) {
      return ((subtotal * raw.clamp(0, 100)) / 100).round();
    }
    return raw.clamp(0, subtotal);
  }

  int _computeTax(int taxable) {
    if (widget.settings.taxPercent <= 0) return 0;
    return (taxable * (widget.settings.taxPercent / 100)).round();
  }

  int _computeTotal(int subtotal) {
    final discount = _computeDiscount(subtotal);
    final taxable = subtotal - discount;
    return taxable + _computeTax(taxable);
  }

  void _fillFullAmount(PaymentMethod method) {
    final subtotal = ref.read(cartProvider).subtotalPkr;
    final total = _computeTotal(subtotal);
    setState(() {
      _cashCtrl.text = method == PaymentMethod.cash ? '$total' : '';
      _digitalCtrl.text = method == PaymentMethod.digital ? '$total' : '';
      _creditCtrl.text = method == PaymentMethod.credit ? '$total' : '';
    });
  }

  Future<void> _pickOrCreateCustomer() async {
    final customers = await ref.read(posDatabaseProvider).getCustomers();
    if (!mounted) return;
    final picked = await showDialog<Customer>(
      context: context,
      builder: (ctx) => _CustomerPickerDialog(initialCustomers: customers),
    );
    if (picked != null) {
      setState(() => _selectedCustomer = picked);
    }
  }

  Future<void> _parkOrder() async {
    final cart = ref.read(cartProvider);
    if (cart.lines.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final db = ref.read(posDatabaseProvider);
      if (cart.resumingParkedOrderId != null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final order = await db.createOrder(
        lines: cart.lines,
        orderType: cart.orderType,
        status: OrderStatus.parked,
        discountPkr: _computeDiscount(cart.subtotalPkr),
        taxPercent: widget.settings.taxPercent,
        customerId: _selectedCustomer?.id,
        staffMember: _selectedOrderTaker,
      );
      ref.read(cartProvider.notifier).clear();
      ref.read(dataRefreshTickProvider.notifier).bump();
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Order ${order.formattedOrderNo} parked')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _completeOrder() async {
    final cart = ref.read(cartProvider);
    if (cart.lines.isEmpty || _saving) return;

    final discount = _computeDiscount(cart.subtotalPkr);
    final total = _computeTotal(cart.subtotalPkr);
    final cashAmt = int.tryParse(_cashCtrl.text.trim()) ?? 0;
    final digitalAmt = int.tryParse(_digitalCtrl.text.trim()) ?? 0;
    final creditAmt = int.tryParse(_creditCtrl.text.trim()) ?? 0;

    if (cashAmt < 0 || digitalAmt < 0 || creditAmt < 0) {
      _showError('Payment amounts cannot be negative.');
      return;
    }
    if (cashAmt + digitalAmt + creditAmt != total) {
      _showError(
        'Payments (${formatPkr(cashAmt + digitalAmt + creditAmt)}) must equal Total (${formatPkr(total)}).',
      );
      return;
    }
    if (creditAmt > 0 && _selectedCustomer == null) {
      _showError('Please select a Customer for Credit (Khata) payment.');
      return;
    }

    final payments = <OrderPaymentInput>[
      if (cashAmt > 0)
        OrderPaymentInput(method: PaymentMethod.cash, amountPkr: cashAmt),
      if (digitalAmt > 0)
        OrderPaymentInput(
          method: PaymentMethod.digital,
          digitalChannel: _digitalChannel,
          amountPkr: digitalAmt,
        ),
      if (creditAmt > 0)
        OrderPaymentInput(method: PaymentMethod.credit, amountPkr: creditAmt),
    ];

    setState(() => _saving = true);
    try {
      final db = ref.read(posDatabaseProvider);
      final OrderDetails order;
      if (cart.resumingParkedOrderId != null) {
        order = await db.completeParkedOrder(
          orderId: cart.resumingParkedOrderId!,
          orderType: cart.orderType,
          discountPkr: discount,
          taxPercent: widget.settings.taxPercent,
          customerId: _selectedCustomer?.id,
          staffMember: _selectedOrderTaker,
          payments: payments,
        );
      } else {
        order = await db.createOrder(
          lines: cart.lines,
          orderType: cart.orderType,
          status: OrderStatus.completed,
          discountPkr: discount,
          taxPercent: widget.settings.taxPercent,
          customerId: _selectedCustomer?.id,
          staffMember: _selectedOrderTaker,
          payments: payments,
        );
      }

      ref.read(cartProvider.notifier).clear();
      ref.read(dataRefreshTickProvider.notifier).bump();
      ref.read(syncServiceProvider).flushOutbox();

      final printer = ref.read(printerServiceProvider);
      final receiptResult = await printer.printLines(
        printer.buildCustomerReceiptLines(order, widget.settings),
      );
      if (_printKot) {
        final kotRes = await printer.printKitchenTicket(
          order,
          isUrdu: _kotLang == KotLanguage.ur,
        );
        if (mounted && !kotRes.printedToHardware) {
          await handlePrintResult(
            context,
            kotRes,
            title: 'KOT ${order.formattedOrderNo} (${_kotLang.label})',
          );
        }
      }

      if (mounted) {
        Navigator.of(context).pop();
        await handlePrintResult(
          context,
          receiptResult,
          title: 'Receipt ${order.formattedOrderNo}',
        );
      }
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final discount = _computeDiscount(cart.subtotalPkr);
    final taxable = cart.subtotalPkr - discount;
    final tax = _computeTax(taxable);
    final total = taxable + tax;

    final cashAmt = int.tryParse(_cashCtrl.text.trim()) ?? 0;
    final digitalAmt = int.tryParse(_digitalCtrl.text.trim()) ?? 0;
    final creditAmt = int.tryParse(_creditCtrl.text.trim()) ?? 0;
    final remaining = total - (cashAmt + digitalAmt + creditAmt);
    final commissionStaff = (ref.watch(staffMembersProvider).value ?? const [])
        .where((s) => s.isActive && s.payType == StaffPayType.commission)
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${BilingualLabels.checkout} (${cart.itemCount})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    formatPkr(total),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SegmentedButton<OrderType>(
                segments: OrderType.values
                    .map((t) => ButtonSegment(
                          value: t,
                          label: Text(
                            '${t.label}\n${t.urduLabel}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ))
                    .toList(),
                selected: {cart.orderType},
                onSelectionChanged: (s) =>
                    ref.read(cartProvider.notifier).setOrderType(s.first),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _discountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: _discountIsPercent
                            ? BilingualLabels.discountPct
                            : BilingualLabels.discountRs,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(_discountIsPercent ? '%' : 'Rs'),
                    selected: _discountIsPercent,
                    onSelected: (v) => setState(() => _discountIsPercent = v),
                  ),
                ],
              ),
              if (discount > 0 || tax > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Subtotal: ${formatPkr(cart.subtotalPkr)}  |  Discount: -${formatPkr(discount)}  |  Tax: ${formatPkr(tax)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text(BilingualLabels.fullCash),
                    onPressed: () => _fillFullAmount(PaymentMethod.cash),
                  ),
                  ActionChip(
                    label: const Text(BilingualLabels.fullDigital),
                    onPressed: () => _fillFullAmount(PaymentMethod.digital),
                  ),
                  ActionChip(
                    label: const Text(BilingualLabels.fullCredit),
                    onPressed: () => _fillFullAmount(PaymentMethod.credit),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cashCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: BilingualLabels.cashPkr,
                  prefixIcon: Icon(Icons.payments_outlined),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _digitalCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: BilingualLabels.digitalPkr,
                        prefixIcon: Icon(Icons.qr_code_2),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<DigitalChannel>(
                      initialValue: _digitalChannel,
                      isDense: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      ),
                      items: DigitalChannel.values
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c.label,
                                    overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _digitalChannel = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _creditCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: BilingualLabels.creditKhataPkr,
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _pickOrCreateCustomer,
                    icon: const Icon(Icons.person_search, size: 18),
                    label: Text(
                      _selectedCustomer?.name ?? BilingualLabels.customerBtn,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                remaining == 0
                    ? BilingualLabels.paymentBalanced
                    : (remaining > 0
                        ? 'Remaining to allocate: ${formatPkr(remaining)}'
                        : 'Overpaid by: ${formatPkr(-remaining)}'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: remaining == 0
                      ? Colors.green.shade700
                      : Colors.orange.shade800,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(BilingualLabels.printKotToggle),
                value: _printKot,
                onChanged: (v) => setState(() => _printKot = v),
              ),
              if (_printKot) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      BilingualLabels.kotLanguage,
                      style: TextStyle(fontSize: 12.5),
                    ),
                    SegmentedButton<KotLanguage>(
                      segments: KotLanguage.values
                          .map((l) => ButtonSegment(
                                value: l,
                                label: Text(l.label),
                              ))
                          .toList(),
                      selected: {_kotLang},
                      onSelectionChanged: (s) =>
                          setState(() => _kotLang = s.first),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (commissionStaff.isNotEmpty) ...[
                DropdownButtonFormField<StaffMember?>(
                  initialValue: _selectedOrderTaker,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Order Taker (Commission)',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                  items: [
                    const DropdownMenuItem<StaffMember?>(
                      value: null,
                      child: Text('None / Counter'),
                    ),
                    ...commissionStaff.map((s) => DropdownMenuItem<StaffMember?>(
                          value: s,
                          child: Text(
                            '${s.name} (${s.commissionPercent.toStringAsFixed(0)}%)',
                          ),
                        )),
                  ],
                  onChanged: (v) => setState(() => _selectedOrderTaker = v),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : _parkOrder,
                      child: const Text(BilingualLabels.holdPark),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _completeOrder,
                      icon: const Icon(Icons.print),
                      label: Text(
                        _saving
                            ? 'Saving...'
                            : BilingualLabels.completeAndPrint,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerPickerDialog extends ConsumerStatefulWidget {
  const _CustomerPickerDialog({required this.initialCustomers});
  final List<Customer> initialCustomers;

  @override
  ConsumerState<_CustomerPickerDialog> createState() =>
      _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends ConsumerState<_CustomerPickerDialog> {
  String _search = '';

  Future<void> _addQuickCustomer() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final created = await showDialog<Customer>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Khata Customer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Customer Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)'),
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
                updatedAt: DateTime.now(),
              );
              await ref.read(posDatabaseProvider).saveCustomer(customer);
              ref.read(dataRefreshTickProvider.notifier).bump();
              if (ctx.mounted) Navigator.of(ctx).pop(customer);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (created != null && mounted) {
      Navigator.of(context).pop(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.initialCustomers
        .where((c) =>
            c.name.toLowerCase().contains(_search.toLowerCase()) ||
            c.phone.contains(_search))
        .toList();

    return AlertDialog(
      title: const Text('Select Customer'),
      content: SizedBox(
        width: double.maxFinite,
        height: 320,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search name or phone...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('No customers found'))
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final c = filtered[i];
                        return ListTile(
                          dense: true,
                          title: Text(c.name),
                          subtitle: c.phone.isNotEmpty ? Text(c.phone) : null,
                          trailing: Text(
                            formatPkr(c.creditBalancePkr),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: c.creditBalancePkr > 0
                                  ? Colors.red.shade700
                                  : Colors.green.shade700,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _addQuickCustomer,
          icon: const Icon(Icons.person_add),
          label: const Text('New Customer'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
