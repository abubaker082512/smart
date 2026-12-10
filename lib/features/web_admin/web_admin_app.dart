import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../firebase_options.dart';
import '../../models/pos_models.dart';
import '../../services/sync_service.dart';
import '../../utils/pkr_format.dart';

class WebAdminApp extends StatelessWidget {
  const WebAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<OwnerSession?>(
      stream: SyncService.sessionChanges,
      builder: (context, sessionSnap) {
        final overrideSession = sessionSnap.data ?? SyncService.webSessionOverride;
        if (overrideSession != null) {
          return _WebAdminDashboardShell(
            uid: overrideSession.uid,
            email: overrideSession.email,
          );
        }
        return StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, snap) {
            final user = snap.data;
            if (user == null) {
              return const _WebOwnerAuthScreen();
            }
            return _WebAdminDashboardShell(
              uid: user.uid,
              email: user.email ?? '',
            );
          },
        );
      },
    );
  }
}

class _WebOwnerAuthScreen extends StatefulWidget {
  const _WebOwnerAuthScreen();

  @override
  State<_WebOwnerAuthScreen> createState() => _WebOwnerAuthScreenState();
}

class _WebOwnerAuthScreenState extends State<_WebOwnerAuthScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isRegister = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.length < 6) {
      setState(() => _error = 'Enter a valid email and 6+ character password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: kIsWeb ? DefaultFirebaseOptions.web : null,
        );
      }
      if (_isRegister) {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: pass,
        );
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: pass,
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.code == 'operation-not-allowed'
          ? 'Email/Password sign-in is disabled in Firebase Console. Enable it under Authentication -> Sign-in method.'
          : (e.message ?? e.code));
    } catch (_) {
      final err = await SyncService.restAuthFallback(
        isRegister: _isRegister,
        email: email,
        password: pass,
      );
      if (err != null && mounted) {
        setState(() => _error = err);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            margin: const EdgeInsets.all(20),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Smart POS by ABT IT',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Owner & Admin Web Portal',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Owner Email',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy
                        ? 'Please wait...'
                        : (_isRegister ? 'Create Owner Account' : 'Sign In')),
                  ),
                  TextButton(
                    onPressed: () =>
                        setState(() => _isRegister = !_isRegister),
                    child: Text(_isRegister
                        ? 'Already have an account? Sign In'
                        : 'New restaurant? Create Owner Account'),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pushReplacementNamed('/'),
                    icon: const Icon(Icons.point_of_sale, size: 16),
                    label: const Text('Go to POS Counter'),
                  ),
                  const Divider(height: 24),
                  const Text(
                    'ABT IT Innovations PVT LTD.\nwww.abtit.online  •  +92-333-5954599',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WebAdminDashboardShell extends StatefulWidget {
  const _WebAdminDashboardShell({required this.uid, required this.email});
  final String uid;
  final String email;

  @override
  State<_WebAdminDashboardShell> createState() =>
      _WebAdminDashboardShellState();
}

class _WebAdminDashboardShellState extends State<_WebAdminDashboardShell> {
  int _index = 0;

  DocumentReference<Map<String, dynamic>> get _shopRef =>
      FirebaseFirestore.instance.collection('shops').doc(widget.uid);

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 800;

    final pages = [
      _WebOverviewTab(shopRef: _shopRef),
      _WebOrdersTab(shopRef: _shopRef),
      _WebCashExpensesTab(shopRef: _shopRef),
      _WebStaffTab(shopRef: _shopRef),
      _WebKhataTab(shopRef: _shopRef),
      _WebUsersTab(shopRef: _shopRef),
      _WebMenuSettingsTab(shopRef: _shopRef),
    ];

    const destinations = [
      NavigationRailDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard),
        label: Text('Dashboard'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.receipt_long_outlined),
        selectedIcon: Icon(Icons.receipt_long),
        label: Text('Orders'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.account_balance_outlined),
        selectedIcon: Icon(Icons.account_balance),
        label: Text('Cash & Expenses'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.badge_outlined),
        selectedIcon: Icon(Icons.badge),
        label: Text('Staff & Comm.'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.account_balance_wallet_outlined),
        selectedIcon: Icon(Icons.account_balance_wallet),
        label: Text('Khata'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.manage_accounts_outlined),
        selectedIcon: Icon(Icons.manage_accounts),
        label: Text('Users'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings),
        label: Text('Menu & Settings'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart POS by ABT IT — Owner Admin'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).pushReplacementNamed('/'),
            icon: const Icon(Icons.point_of_sale),
            label: const Text('Open POS'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                widget.email,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              SyncService.webSessionOverride = null;
              await FirebaseAuth.instance.signOut();
            },
          ),
        ],
      ),
      body: Row(
        children: [
          if (isWide)
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              extended: MediaQuery.of(context).size.width >= 1100,
              destinations: destinations,
            ),
          Expanded(child: pages[_index]),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.dashboard), label: 'Home'),
                NavigationDestination(
                    icon: Icon(Icons.receipt_long), label: 'Orders'),
                NavigationDestination(
                    icon: Icon(Icons.account_balance), label: 'Cash'),
                NavigationDestination(icon: Icon(Icons.badge), label: 'Staff'),
                NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet), label: 'Khata'),
                NavigationDestination(
                    icon: Icon(Icons.manage_accounts), label: 'Users'),
                NavigationDestination(
                    icon: Icon(Icons.settings), label: 'Settings'),
              ],
            ),
    );
  }
}

class _WebOverviewTab extends StatelessWidget {
  const _WebOverviewTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: shopRef.collection('orders').snapshots(),
      builder: (context, orderSnap) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: shopRef.collection('cash_entries').snapshots(),
          builder: (context, cashSnap) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: shopRef.collection('customers').snapshots(),
              builder: (context, custSnap) {
                final orders = orderSnap.data?.docs ?? [];
                final cashEntries = cashSnap.data?.docs ?? [];
                final customers = custSnap.data?.docs ?? [];

                int completed = 0;
                int voided = 0;
                int netSales = 0;
                int commissionTotal = 0;
                for (final d in orders) {
                  final m = d.data();
                  if (m['status'] == 'completed') {
                    completed++;
                    netSales += (m['total_pkr'] as num?)?.toInt() ?? 0;
                    commissionTotal +=
                        (m['commission_pkr'] as num?)?.toInt() ?? 0;
                  } else if (m['status'] == 'voided') {
                    voided++;
                  }
                }

                int expenses = 0;
                int cashouts = 0;
                int ownerCashIn = 0;
                int staffPayouts = 0;
                for (final d in cashEntries) {
                  final m = d.data();
                  final amt = (m['amount_pkr'] as num?)?.toInt() ?? 0;
                  switch (m['entry_type']) {
                    case 'expense':
                      expenses += amt;
                    case 'cashout':
                      cashouts += amt;
                    case 'owner_cash_in':
                      ownerCashIn += amt;
                    case 'staff_payout':
                      staffPayouts += amt;
                  }
                }

                final totalKhata = customers.fold<int>(
                  0,
                  (acc, d) =>
                      acc + ((d.data()['credit_balance_pkr'] as num?)?.toInt() ?? 0),
                );
                final netBalance =
                    (netSales + ownerCashIn) - (expenses + cashouts + staffPayouts);

                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text(
                      'Live Business Overview',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _kpiCard('Total Sales', formatPkr(netSales),
                            '$completed completed • $voided voided', Colors.blue),
                        _kpiCard(
                            'Net Cash Balance',
                            formatPkr(netBalance),
                            'Includes Owner Extra Cash',
                            netBalance < 0 ? Colors.red : Colors.green),
                        _kpiCard('Total Khata Receivable', formatPkr(totalKhata),
                            '${customers.length} customers', Colors.orange),
                        _kpiCard('Expenses', formatPkr(expenses),
                            'Cashouts: ${formatPkr(cashouts)}', Colors.deepOrange),
                        _kpiCard('Owner Extra Cash', formatPkr(ownerCashIn),
                            'Added to balance drawer', Colors.teal),
                        _kpiCard('Staff Payouts', formatPkr(staffPayouts),
                            'Commissions earned: ${formatPkr(commissionTotal)}', Colors.purple),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _kpiCard(String title, String value, String sub, Color color) {
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(sub, style: const TextStyle(fontSize: 11.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebOrdersTab extends StatelessWidget {
  const _WebOrdersTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: shopRef
          .collection('orders')
          .orderBy('created_at', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('No synced orders yet'));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (_, i) {
            final m = docs[i].data();
            final no = (m['daily_order_no'] as num?)?.toInt() ?? 0;
            final total = (m['total_pkr'] as num?)?.toInt() ?? 0;
            final status = (m['status'] as String?) ?? 'completed';
            final staff = m['staff_name'] as String?;
            return Card(
              child: ListTile(
                title: Text(
                  '#${no.toString().padLeft(3, '0')} • ${(m['order_type'] ?? '').toString().toUpperCase()}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${m['created_at'] ?? ''}${staff != null ? ' • Order Taker: $staff' : ''}',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(formatPkr(total),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(status.toUpperCase(),
                        style: TextStyle(
                            fontSize: 11,
                            color: status == 'voided'
                                ? Colors.red
                                : Colors.green)),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _WebCashExpensesTab extends StatelessWidget {
  const _WebCashExpensesTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  Future<void> _add(BuildContext context, CashEntryType type) async {
    final amtCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: type.label);
    final noteCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add ${type.label}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (PKR) *'),
            ),
            TextField(
              controller: catCtrl,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Note'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final amt = int.tryParse(amtCtrl.text.trim()) ?? 0;
              if (amt <= 0) return;
              final id = const Uuid().v4();
              await shopRef.collection('cash_entries').doc(id).set({
                'id': id,
                'entry_type': type.dbValue,
                'category': catCtrl.text.trim(),
                'amount_pkr': amt,
                'note': noteCtrl.text.trim(),
                'created_at': DateTime.now().toIso8601String(),
              });
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _add(context, CashEntryType.ownerCashIn),
                icon: const Icon(Icons.add_card),
                label: const Text('Add Owner Extra Cash'),
              ),
              OutlinedButton.icon(
                onPressed: () => _add(context, CashEntryType.expense),
                icon: const Icon(Icons.receipt),
                label: const Text('Add Expense'),
              ),
              OutlinedButton.icon(
                onPressed: () => _add(context, CashEntryType.cashout),
                icon: const Icon(Icons.outbox),
                label: const Text('Add Cashout'),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: shopRef
                .collection('cash_entries')
                .orderBy('created_at', descending: true)
                .snapshots(),
            builder: (_, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snap.data!.docs;
              if (docs.isEmpty) {
                return const Center(child: Text('No cash entries yet'));
              }
              return ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: docs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final e = CashEntry.fromMap(docs[i].data());
                  return Card(
                    child: ListTile(
                      title: Text('${e.entryType.label} • ${e.category}'),
                      subtitle: Text('${e.createdAt} ${e.note}'),
                      trailing: Text(
                        '${e.isInflow ? '+' : '-'}${formatPkr(e.amountPkr)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: e.isInflow ? Colors.green : Colors.red,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WebStaffTab extends StatelessWidget {
  const _WebStaffTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  Future<void> _addStaff(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final rateCtrl = TextEditingController(text: '20');
    StaffPayType payType = StaffPayType.commission;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Staff / Order Taker'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name *')),
              TextField(
                  controller: phoneCtrl,
                  decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 10),
              SegmentedButton<StaffPayType>(
                segments: StaffPayType.values
                    .map((t) => ButtonSegment(value: t, label: Text(t.label)))
                    .toList(),
                selected: {payType},
                onSelectionChanged: (s) => setState(() => payType = s.first),
              ),
              TextField(
                controller: rateCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: payType == StaffPayType.dailyWage
                      ? 'Daily Wage (PKR)'
                      : 'Commission (%)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final id = const Uuid().v4();
                await shopRef.collection('staff_members').doc(id).set({
                  'id': id,
                  'name': name,
                  'phone': phoneCtrl.text.trim(),
                  'pay_type': payType.dbValue,
                  'daily_wage_pkr': payType == StaffPayType.dailyWage
                      ? (int.tryParse(rateCtrl.text.trim()) ?? 0)
                      : 0,
                  'commission_percent': payType == StaffPayType.commission
                      ? (double.tryParse(rateCtrl.text.trim()) ?? 0)
                      : 0,
                  'is_active': true,
                  'updated_at': DateTime.now().toIso8601String(),
                });
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addStaff(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Staff'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: shopRef.collection('staff_members').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No staff members yet'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, i) {
              final d = docs[i].data();
              final isComm = d['pay_type'] == 'commission';
              return Card(
                child: ListTile(
                  title: Text(d['name'] as String? ?? ''),
                  subtitle: Text(isComm
                      ? 'Order Taker • ${d['commission_percent']}% Commission'
                      : 'Daily Wage • ${formatPkr((d['daily_wage_pkr'] as num?)?.toInt() ?? 0)}/day'),
                  trailing: Text(d['phone'] as String? ?? ''),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _WebKhataTab extends StatelessWidget {
  const _WebKhataTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: shopRef
          .collection('customers')
          .orderBy('credit_balance_pkr', descending: true)
          .snapshots(),
      builder: (_, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('No Khata customers yet'));
        return ListView.separated(
          padding: const EdgeInsets.all(14),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (_, i) {
            final d = docs[i].data();
            final bal = (d['credit_balance_pkr'] as num?)?.toInt() ?? 0;
            return Card(
              child: ListTile(
                title: Text(d['name'] as String? ?? ''),
                subtitle: Text(d['phone'] as String? ?? ''),
                trailing: Text(
                  formatPkr(bal),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: bal > 0 ? Colors.red : Colors.green,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _WebMenuSettingsTab extends StatefulWidget {
  const _WebMenuSettingsTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  @override
  State<_WebMenuSettingsTab> createState() => _WebMenuSettingsTabState();
}

class _WebMenuSettingsTabState extends State<_WebMenuSettingsTab> {
  final _nameCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _taxCtrl = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addrCtrl.dispose();
    _phoneCtrl.dispose();
    _footerCtrl.dispose();
    _taxCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: widget.shopRef.snapshots(),
      builder: (_, snap) {
        final data = snap.data?.data() ?? {};
        if (!_loaded && snap.hasData) {
          _loaded = true;
          _nameCtrl.text = (data['shop_name'] as String?) ?? '';
          _addrCtrl.text = (data['shop_address'] as String?) ?? '';
          _phoneCtrl.text = (data['shop_phone'] as String?) ?? '';
          _footerCtrl.text = (data['receipt_footer'] as String?) ?? '';
          _taxCtrl.text = ((data['tax_percent'] as num?) ?? 0).toString();
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Restaurant Details',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                  labelText: 'Restaurant Name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _addrCtrl,
              decoration: const InputDecoration(
                  labelText: 'Address', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phoneCtrl,
              decoration: const InputDecoration(
                  labelText: 'Phone', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _footerCtrl,
              decoration: const InputDecoration(
                  labelText: 'Receipt Footer', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _taxCtrl,
              decoration: const InputDecoration(
                  labelText: 'Tax %', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                await widget.shopRef.set({
                  'shop_name': _nameCtrl.text.trim(),
                  'shop_address': _addrCtrl.text.trim(),
                  'shop_phone': _phoneCtrl.text.trim(),
                  'receipt_footer': _footerCtrl.text.trim(),
                  'tax_percent': double.tryParse(_taxCtrl.text.trim()) ?? 0.0,
                  'updated_at': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Restaurant details updated')),
                  );
                }
              },
              child: const Text('Save Restaurant Details'),
            ),
            const SizedBox(height: 24),
            const Card(
              color: Color(0xFF1A1A2E),
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text('Smart POS by ABT IT',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text(
                      'ABT IT Innovations PVT LTD.  •  www.abtit.online  •  +92-333-5954599',
                      style: TextStyle(color: Color(0xFFFF922B), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _WebUsersTab extends StatelessWidget {
  const _WebUsersTab({required this.shopRef});
  final DocumentReference<Map<String, dynamic>> shopRef;

  Future<void> _editUser(
    BuildContext context, {
    PosUser? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.displayName ?? '');
    final userCtrl = TextEditingController(text: existing?.username ?? '');
    final passCtrl = TextEditingController(text: existing?.password ?? '');
    PosUserRole role = existing?.role ?? PosUserRole.cashier;
    bool isActive = existing?.isActive ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add POS User' : 'Edit ${existing.username}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Display Name *')),
              TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(labelText: 'Username *')),
              TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(labelText: 'Password *')),
              const SizedBox(height: 8),
              DropdownButtonFormField<PosUserRole>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: PosUserRole.values
                    .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => role = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                value: isActive,
                onChanged: (v) => setState(() => isActive = v),
              ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await shopRef.collection('pos_users').doc(existing.id).delete();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Delete'),
              ),
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final n = nameCtrl.text.trim();
                final u = userCtrl.text.trim();
                final p = passCtrl.text;
                if (n.isEmpty || u.isEmpty || p.isEmpty) return;
                final id = existing?.id ?? const Uuid().v4();
                await shopRef.collection('pos_users').doc(id).set({
                  'id': id,
                  'username': u,
                  'password': p,
                  'display_name': n,
                  'role': role.dbValue,
                  'is_active': isActive,
                  'updated_at': DateTime.now().toIso8601String(),
                }, SetOptions(merge: true));
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editUser(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: shopRef.collection('pos_users').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No POS users synced yet'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, i) {
              final u = PosUser.fromMap(docs[i].data());
              return Card(
                child: ListTile(
                  title: Text('${u.displayName} (@${u.username})',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      '${u.role.label} • ${u.isActive ? 'Active' : 'Disabled'}'),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _editUser(context, existing: u),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
