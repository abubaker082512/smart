import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/pkr_format.dart';

class CashStaffScreen extends ConsumerWidget {
  const CashStaffScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Expenses, Cash & Staff'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Expenses & Cash'),
              Tab(text: 'Staff & Commission'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _CashRegisterTab(),
            _StaffTab(),
          ],
        ),
      ),
    );
  }
}

class _CashRegisterTab extends ConsumerWidget {
  const _CashRegisterTab();

  Future<void> _addEntryDialog(
    BuildContext context,
    WidgetRef ref,
    CashEntryType type,
  ) async {
    final amountCtrl = TextEditingController();
    final catCtrl = TextEditingController(
      text: switch (type) {
        CashEntryType.expense => 'Groceries / Kitchen',
        CashEntryType.cashout => 'Owner Cashout',
        CashEntryType.ownerCashIn => 'Owner Cash Balance',
        CashEntryType.staffPayout => 'Staff Payout',
      },
    );
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add ${type.label}'),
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
            const SizedBox(height: 8),
            TextField(
              controller: catCtrl,
              decoration: const InputDecoration(
                labelText: 'Category / Reason',
                border: OutlineInputBorder(),
              ),
            ),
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
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final amt = int.tryParse(amountCtrl.text.trim()) ?? 0;
              if (amt <= 0) return;
              await ref.read(posDatabaseProvider).addCashEntry(
                    entryType: type,
                    amountPkr: amt,
                    category: catCtrl.text.trim(),
                    note: noteCtrl.text.trim(),
                  );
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(posDatabaseProvider);
    ref.watch(dataRefreshTickProvider);
    final entriesAsync = ref.watch(cashEntriesProvider);

    return Column(
      children: [
        FutureBuilder<DailySummary>(
          future: db.getDailySummary(DateTime.now()),
          builder: (ctx, snap) {
            final summary = snap.data;
            final netDrawer = summary?.expectedCashInDrawerPkr ?? 0;
            final isMinus = netDrawer < 0;
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isMinus
                    ? Colors.red.shade50
                    : Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
                border: isMinus ? Border.all(color: Colors.red.shade300) : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Today's Net Cash Drawer",
                            style: TextStyle(fontSize: 12),
                          ),
                          Text(
                            formatPkr(netDrawer),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: isMinus ? Colors.red.shade800 : null,
                            ),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: () => _addEntryDialog(
                          context,
                          ref,
                          CashEntryType.ownerCashIn,
                        ),
                        icon: const Icon(Icons.add_card, size: 18),
                        label: const Text('Add Extra Cash'),
                      ),
                    ],
                  ),
                  if (summary != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Expenses: ${formatPkr(summary.expensesPkr)}  •  Cashouts: ${formatPkr(summary.cashoutsPkr)}  •  Extra Cash: ${formatPkr(summary.ownerCashInPkr)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _addEntryDialog(context, ref, CashEntryType.expense),
                  icon: const Icon(Icons.receipt_outlined, size: 18),
                  label: const Text('Add Expense'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _addEntryDialog(context, ref, CashEntryType.cashout),
                  icon: const Icon(Icons.outbox, size: 18),
                  label: const Text('Add Cashout'),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: entriesAsync.when(
            data: (entries) {
              if (entries.isEmpty) {
                return const Center(
                  child: Text('No expenses, cashouts, or extra cash yet'),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (ctx, i) {
                  final e = entries[i];
                  return Card(
                    child: ListTile(
                      dense: true,
                      title: Text(
                        '${e.entryType.label}${e.category.isNotEmpty ? ' • ${e.category}' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${formatReceiptTime(e.createdAt)}${e.note.isNotEmpty ? ' • ${e.note}' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${e.isInflow ? '+' : '-'}${formatPkr(e.amountPkr)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: e.isInflow
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () async {
                              await ref
                                  .read(posDatabaseProvider)
                                  .deleteCashEntry(e.id);
                              ref.read(dataRefreshTickProvider.notifier).bump();
                              ref.read(syncServiceProvider).flushOutbox();
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }
}

class _StaffTab extends ConsumerWidget {
  const _StaffTab();

  Future<void> _addOrEditStaffDialog(
    BuildContext context,
    WidgetRef ref, {
    StaffMember? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final wageCtrl = TextEditingController(
      text: existing != null && existing.dailyWagePkr > 0
          ? '${existing.dailyWagePkr}'
          : '',
    );
    final commCtrl = TextEditingController(
      text: existing != null && existing.commissionPercent > 0
          ? '${existing.commissionPercent}'
          : '20',
    );
    StaffPayType payType = existing?.payType ?? StaffPayType.dailyWage;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Staff Member' : 'Edit Staff'),
          content: SingleChildScrollView(
            child: Column(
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
                const SizedBox(height: 10),
                SegmentedButton<StaffPayType>(
                  segments: StaffPayType.values
                      .map((t) => ButtonSegment(value: t, label: Text(t.label)))
                      .toList(),
                  selected: {payType},
                  onSelectionChanged: (s) => setState(() => payType = s.first),
                ),
                const SizedBox(height: 10),
                if (payType == StaffPayType.dailyWage)
                  TextField(
                    controller: wageCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Daily Wage (PKR/day) *',
                      border: OutlineInputBorder(),
                    ),
                  )
                else
                  TextField(
                    controller: commCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Order Commission (%) e.g. 20 *',
                      border: OutlineInputBorder(),
                    ),
                  ),
              ],
            ),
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
                final member = StaffMember(
                  id: existing?.id ?? const Uuid().v4(),
                  name: name,
                  phone: phoneCtrl.text.trim(),
                  payType: payType,
                  dailyWagePkr: payType == StaffPayType.dailyWage
                      ? (int.tryParse(wageCtrl.text.trim()) ?? 0)
                      : 0,
                  commissionPercent: payType == StaffPayType.commission
                      ? (double.tryParse(commCtrl.text.trim()) ?? 0)
                      : 0,
                  updatedAt: DateTime.now(),
                );
                await ref.read(posDatabaseProvider).saveStaffMember(member);
                ref.read(dataRefreshTickProvider.notifier).bump();
                ref.read(syncServiceProvider).flushOutbox();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _payStaffDialog(
    BuildContext context,
    WidgetRef ref,
    StaffMember member,
    int suggestedAmount,
  ) async {
    final amtCtrl = TextEditingController(
      text: suggestedAmount > 0 ? '$suggestedAmount' : '',
    );
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Pay ${member.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Payout Amount (PKR) *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (e.g., Today wage / Commission)',
                border: OutlineInputBorder(),
              ),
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
              final amt = int.tryParse(amtCtrl.text.trim()) ?? 0;
              if (amt <= 0) return;
              await ref.read(posDatabaseProvider).addCashEntry(
                    entryType: CashEntryType.staffPayout,
                    amountPkr: amt,
                    category: member.payType.label,
                    staffId: member.id,
                    staffName: member.name,
                    note: noteCtrl.text.trim().isEmpty
                        ? member.name
                        : noteCtrl.text.trim(),
                  );
              ref.read(dataRefreshTickProvider.notifier).bump();
              ref.read(syncServiceProvider).flushOutbox();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Record Payout'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(posDatabaseProvider);
    final staffAsync = ref.watch(staffMembersProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditStaffDialog(context, ref),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Staff'),
      ),
      body: staffAsync.when(
        data: (staff) {
          if (staff.isEmpty) {
            return const Center(
              child: Text(
                'No staff yet.\nAdd Daily Wage workers or Commission Order Takers.',
                textAlign: TextAlign.center,
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
            itemCount: staff.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, i) {
              final m = staff[i];
              return FutureBuilder<List<int>>(
                future: Future.wait([
                  db.getStaffCommissionEarned(m.id),
                  db.getStaffTotalPaid(m.id),
                ]),
                builder: (_, snap) {
                  final earned = snap.data?[0] ?? 0;
                  final paid = snap.data?[1] ?? 0;
                  final payable = (earned - paid).clamp(0, 1 << 30);
                  final suggested = m.payType == StaffPayType.dailyWage
                      ? m.dailyWagePkr
                      : payable;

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
                                m.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  m.payType == StaffPayType.dailyWage
                                      ? '${formatPkr(m.dailyWagePkr)}/day'
                                      : '${m.commissionPercent.toStringAsFixed(0)}% Comm.',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          if (m.payType == StaffPayType.commission)
                            Text(
                              'Earned: ${formatPkr(earned)}  •  Paid: ${formatPkr(paid)}  •  Payable: ${formatPkr(payable)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            Text(
                              'Total Paid: ${formatPkr(paid)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              FilledButton.tonal(
                                onPressed: () =>
                                    _payStaffDialog(context, ref, m, suggested),
                                child: Text(
                                  m.payType == StaffPayType.dailyWage
                                      ? 'Pay Daily Wage'
                                      : 'Pay Commission',
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => _addOrEditStaffDialog(
                                  context,
                                  ref,
                                  existing: m,
                                ),
                                child: const Text('Edit'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
