import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/cash/cash_staff_screen.dart';
import 'features/khata/khata_screen.dart';
import 'features/menu/menu_management_screen.dart';
import 'features/orders/orders_screen.dart';
import 'features/pos/pos_screen.dart';
import 'features/reports/z_report_settings_screen.dart';
import 'features/splash/splash_screen.dart';
import 'features/web_admin/web_admin_app.dart';
import 'firebase_options.dart';
import 'models/pos_models.dart';
import 'providers/pos_providers.dart';
import 'widgets/pos_dialogs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: kIsWeb ? DefaultFirebaseOptions.web : null,
    );
  } catch (_) {}
  runApp(const ProviderScope(child: SunmiPosApp()));
}

class SunmiPosApp extends StatelessWidget {
  const SunmiPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isAdminPath =
        kIsWeb && Uri.base.path.toLowerCase().contains('/admin');
    return MaterialApp(
      title: 'Smart POS by ABT IT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFFD9480F),
        useMaterial3: true,
      ),
      initialRoute: isAdminPath ? '/admin' : '/',
      onGenerateRoute: (settings) {
        final name = settings.name ?? '/';
        if (name.toLowerCase().startsWith('/admin')) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const WebAdminApp(),
          );
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SplashScreen(),
        );
      },
    );
  }
}

class PosHomeShell extends ConsumerStatefulWidget {
  const PosHomeShell({super.key});

  @override
  ConsumerState<PosHomeShell> createState() => _PosHomeShellState();
}

class _PosHomeShellState extends ConsumerState<PosHomeShell> {
  int _tabIndex = 0;

  Future<void> _openPinProtected(Widget screen, String title) async {
    final settings =
        ref.read(settingsProvider).value ?? const AppSettings();
    final ok = await promptManagerPin(
      context,
      expectedPin: settings.managerPin,
      title: title,
    );
    if (!ok || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(settingsProvider).value ?? const AppSettings();
    final pendingSync = ref.watch(pendingOutboxCountProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          settings.shopName,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Chip(
              visualDensity: VisualDensity.compact,
              label: Text(
                pendingSync == 0 ? 'Synced' : '$pendingSync Pending',
                style: const TextStyle(fontSize: 11),
              ),
              avatar: Icon(
                pendingSync == 0 ? Icons.cloud_done : Icons.cloud_upload,
                size: 16,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Expenses, Cash & Staff',
            icon: const Icon(Icons.account_balance_outlined),
            onPressed: () => _openPinProtected(
              const CashStaffScreen(),
              'Unlock Expenses & Staff',
            ),
          ),
          IconButton(
            tooltip: 'Menu & Inventory',
            icon: const Icon(Icons.restaurant_menu),
            onPressed: () => _openPinProtected(
              const MenuManagementScreen(),
              'Unlock Menu Management',
            ),
          ),
          IconButton(
            tooltip: 'Z-Report & Settings',
            icon: const Icon(Icons.assessment_outlined),
            onPressed: () => _openPinProtected(
              const ZReportSettingsScreen(),
              'Unlock Z-Report & Settings',
            ),
          ),
          if (kIsWeb)
            IconButton(
              tooltip: 'Admin Portal',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () =>
                  Navigator.of(context).pushNamed('/admin'),
            ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          const PosScreen(),
          OrdersScreen(onResumeToCounter: () => setState(() => _tabIndex = 0)),
          const KhataScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.point_of_sale),
            label: 'POS',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet),
            label: 'Khata',
          ),
        ],
      ),
    );
  }
}
