import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/pkr_format.dart';
import '../../widgets/pos_dialogs.dart';
import '../users/user_management_screen.dart';

class ZReportSettingsScreen extends ConsumerStatefulWidget {
  const ZReportSettingsScreen({super.key});

  @override
  ConsumerState<ZReportSettingsScreen> createState() =>
      _ZReportSettingsScreenState();
}

class _ZReportSettingsScreenState extends ConsumerState<ZReportSettingsScreen> {
  final _shopNameCtrl = TextEditingController();
  final _shopAddrCtrl = TextEditingController();
  final _shopPhoneCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _taxCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loaded = false;
  bool _authBusy = false;

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _shopAddrCtrl.dispose();
    _shopPhoneCtrl.dispose();
    _footerCtrl.dispose();
    _taxCtrl.dispose();
    _pinCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _populate(AppSettings s) {
    if (_loaded) return;
    _loaded = true;
    _shopNameCtrl.text = s.shopName;
    _shopAddrCtrl.text = s.shopAddress;
    _shopPhoneCtrl.text = s.shopPhone;
    _footerCtrl.text = s.receiptFooter;
    _taxCtrl.text = s.taxPercent.toString();
    _pinCtrl.text = s.managerPin;
  }

  Future<void> _saveSettings(AppSettings current) async {
    final updated = current.copyWith(
      shopName: _shopNameCtrl.text.trim().isEmpty
          ? current.shopName
          : _shopNameCtrl.text.trim(),
      shopAddress: _shopAddrCtrl.text.trim(),
      shopPhone: _shopPhoneCtrl.text.trim(),
      receiptFooter: _footerCtrl.text.trim(),
      taxPercent: double.tryParse(_taxCtrl.text.trim()) ?? 0.0,
      managerPin: _pinCtrl.text.trim().length >= 4
          ? _pinCtrl.text.trim()
          : current.managerPin,
    );
    await ref.read(posDatabaseProvider).saveSettings(updated);
    await ref.read(syncServiceProvider).syncShopProfile(updated);
    ref.read(dataRefreshTickProvider.notifier).bump();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restaurant details & settings saved')),
      );
    }
  }

  Future<void> _handleAuth({required bool isRegister}) async {
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;
    if (email.isEmpty || pass.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid email and password (6+ characters)'),
        ),
      );
      return;
    }
    setState(() => _authBusy = true);
    final sync = ref.read(syncServiceProvider);
    final err = isRegister
        ? await sync.registerOwner(email: email, password: pass)
        : await sync.signIn(email: email, password: pass);
    ref.read(dataRefreshTickProvider.notifier).bump();
    if (mounted) {
      setState(() => _authBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'Signed in & synced with Firebase'),
          backgroundColor: err != null ? Colors.red.shade700 : null,
        ),
      );
    }
  }

  Future<void> _exportBackup() async {
    final jsonStr = await ref.read(posDatabaseProvider).exportBackupJson();
    if (kIsWeb) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('JSON Backup'),
          content: SizedBox(
            width: 420,
            height: 300,
            child: SingleChildScrollView(
              child: SelectableText(
                jsonStr,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/smart_pos_backup_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(jsonStr);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup saved: ${file.path}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(settingsProvider).value ?? const AppSettings();
    _populate(settings);
    final db = ref.watch(posDatabaseProvider);
    final sync = ref.watch(syncServiceProvider);
    final pendingSync = ref.watch(pendingOutboxCountProvider).value ?? 0;
    final user = sync.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Day-End Z-Report & Settings')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          FutureBuilder<DailySummary>(
            future: db.getDailySummary(DateTime.now()),
            builder: (ctx, snap) {
              if (!snap.hasData) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              final s = snap.data!;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Today (${formatDateOnly(s.date)})',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: () async {
                              final printer = ref.read(printerServiceProvider);
                              final res = await printer.printLines(
                                printer.buildZReportLines(s, settings),
                              );
                              if (context.mounted) {
                                await handlePrintResult(
                                  context,
                                  res,
                                  title: 'Day-End Z-Report',
                                );
                              }
                            },
                            icon: const Icon(Icons.print, size: 18),
                            label: const Text('Print Z-Report'),
                          ),
                        ],
                      ),
                      const Divider(),
                      _summaryRow('Completed Orders', '${s.completedOrders}'),
                      _summaryRow('Voided Orders', '${s.voidedOrders}'),
                      _summaryRow('Net Sales', formatPkr(s.netSalesPkr),
                          bold: true),
                      _summaryRow('Cash Sales', formatPkr(s.cashSalesPkr)),
                      _summaryRow('Digital Sales', formatPkr(s.digitalSalesPkr)),
                      _summaryRow('Credit Issued', formatPkr(s.creditIssuedPkr)),
                      _summaryRow(
                        'Khata Collected (Cash)',
                        formatPkr(s.creditCollectedCashPkr),
                      ),
                      _summaryRow(
                        'Owner Extra Cash Added',
                        '+${formatPkr(s.ownerCashInPkr)}',
                      ),
                      _summaryRow(
                        'Expenses',
                        '-${formatPkr(s.expensesPkr)}',
                      ),
                      _summaryRow(
                        'Cashouts',
                        '-${formatPkr(s.cashoutsPkr)}',
                      ),
                      _summaryRow(
                        'Staff Payouts (Wages/Comm)',
                        '-${formatPkr(s.staffPayoutsPkr)}',
                      ),
                      const Divider(),
                      _summaryRow(
                        'Net Cash in Drawer',
                        formatPkr(s.expectedCashInDrawerPkr),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Restaurant & Receipt Details',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _shopNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Restaurant / Shop Name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _shopAddrCtrl,
            decoration: const InputDecoration(
              labelText: 'Restaurant Address',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _shopPhoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Restaurant Phone',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _footerCtrl,
            decoration: const InputDecoration(
              labelText: 'Receipt Footer Message',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _taxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tax / GST (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Manager PIN',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Default KOT Language',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              SegmentedButton<KotLanguage>(
                segments: KotLanguage.values
                    .map((l) => ButtonSegment(
                          value: l,
                          label: Text(l.label),
                        ))
                    .toList(),
                selected: {KotLanguage.fromCode(settings.defaultKotLanguage)},
                onSelectionChanged: (s) async {
                  final updated =
                      settings.copyWith(defaultKotLanguage: s.first.code);
                  await ref.read(posDatabaseProvider).saveSettings(updated);
                  await ref.read(syncServiceProvider).syncShopProfile(updated);
                  ref.read(dataRefreshTickProvider.notifier).bump();
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => _saveSettings(settings),
            icon: const Icon(Icons.save),
            label: const Text('Save Restaurant Details'),
          ),
          const SizedBox(height: 18),
          Text(
            'Owner Cloud Account ($pendingSync pending)',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: user != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.verified_user,
                                color: Colors.green),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Signed In (Firebase Sync Active)',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  Text(user.email ?? user.uid,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final err = await sync.flushOutbox();
                                  ref
                                      .read(dataRefreshTickProvider.notifier)
                                      .bump();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            err ?? 'Cloud sync complete'),
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.sync),
                                label: const Text('Sync Now'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () async {
                                await sync.signOut();
                                if (mounted) setState(() {});
                              },
                              child: const Text('Sign Out'),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Sign in or register an Owner account to sync live sales & Khata to the Owner Admin mobile app.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Owner Email',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _passwordCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Password (6+ chars)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                onPressed: _authBusy
                                    ? null
                                    : () => _handleAuth(isRegister: false),
                                child: Text(_authBusy ? 'Wait...' : 'Sign In'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _authBusy
                                    ? null
                                    : () => _handleAuth(isRegister: true),
                                child: const Text('Create Account'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const UserManagementScreen(),
                ),
              );
            },
            icon: const Icon(Icons.manage_accounts),
            label: const Text('Manage POS Users (Owner / Manager / Cashier)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _exportBackup,
            icon: const Icon(Icons.download),
            label: const Text('Export Local Backup (JSON)'),
          ),
          const SizedBox(height: 20),
          Card(
            color: const Color(0xFF1A1A2E),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: const [
                  Text(
                    'Smart POS by ABT IT',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Powered by ABT IT Innovations PVT LTD.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'www.abtit.online  •  +92-333-5954599',
                    style: TextStyle(
                      color: Color(0xFFFF922B),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      fontSize: bold ? 15 : 13.5,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}
