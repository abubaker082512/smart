import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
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
import 'features/users/pos_login_screen.dart';
import 'features/web_admin/web_admin_app.dart';
import 'firebase_options.dart';
import 'models/pos_models.dart';
import 'providers/pos_providers.dart';
import 'services/sync_service.dart';
import 'utils/bilingual_labels.dart';
import 'widgets/pos_dialogs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SyncService.restoreWebSession();
  try {
    await Firebase.initializeApp(
      options: kIsWeb ? DefaultFirebaseOptions.web : null,
    );
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }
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
      onGenerateInitialRoutes: (initialRoute) {
        if (initialRoute.toLowerCase().startsWith('/admin') || isAdminPath) {
          return [
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/admin'),
              builder: (_) => const WebAdminApp(),
            ),
          ];
        }
        return [
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/'),
            builder: (_) => const SplashScreen(),
          ),
        ];
      },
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
  StreamSubscription<User?>? _authSub;
  Timer? _autoSyncTimer;

  @override
  void initState() {
    super.initState();
    try {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((_) {
        if (mounted) {
          ref.read(dataRefreshTickProvider.notifier).bump();
        }
      });
    } catch (_) {}
    _autoSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      final sync = ref.read(syncServiceProvider);
      if (sync.isAuthenticated) {
        await sync.flushOutbox();
        if (mounted) ref.read(dataRefreshTickProvider.notifier).bump();
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _autoSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _showQuickCloudSignIn() async {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? err;
    bool busy = false;
    bool isRegister = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(
            isRegister
                ? 'Create Owner Cloud Account'
                : 'Sign In to Firebase Sync',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Use the same Owner Email & Password on your Sunmi V2 Pro and Web to sync your restaurant name, menu, orders, and Khata.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Owner Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password (6+ chars)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!, style: TextStyle(color: Colors.red.shade700)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                        isRegister = !isRegister;
                        err = null;
                      }),
              child: Text(isRegister ? 'Have account? Sign In' : 'Create Account'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        err = null;
                      });
                      final sync = ref.read(syncServiceProvider);
                      final msg = isRegister
                          ? await sync.registerOwner(
                              email: emailCtrl.text.trim(),
                              password: passCtrl.text,
                            )
                          : await sync.signIn(
                              email: emailCtrl.text.trim(),
                              password: passCtrl.text,
                            );
                      if (msg != null) {
                        setState(() {
                          busy = false;
                          err = msg;
                        });
                        return;
                      }
                      await ref.read(posDatabaseProvider).seedSampleMenuIfEmpty();
                      ref.read(dataRefreshTickProvider.notifier).bump();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
              child: Text(busy
                  ? 'Please wait...'
                  : (isRegister ? 'Create Account' : 'Sign In')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPinProtected(Widget screen, String title) async {
    final currentUser = ref.read(currentPosUserProvider);
    if (currentUser == null || !currentUser.role.isManagerOrOwner) {
      final settings =
          ref.read(settingsProvider).value ?? const AppSettings();
      final ok = await promptManagerPin(
        context,
        expectedPin: settings.managerPin,
        title: title,
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(settingsProvider).value ?? const AppSettings();
    final pendingSync = ref.watch(pendingOutboxCountProvider).value ?? 0;
    final syncUser = ref.watch(syncServiceProvider).activeSession;
    final posUser = ref.watch(currentPosUserProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A2E),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              settings.shopName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            if (posUser != null)
              Text(
                '${posUser.displayName} (${posUser.role.label})',
                style: const TextStyle(fontSize: 11, color: Color(0xFFFF922B)),
              ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              onTap: () async {
                if (syncUser == null) {
                  await _showQuickCloudSignIn();
                  return;
                }
                final err = await ref.read(syncServiceProvider).flushOutbox();
                ref.read(dataRefreshTickProvider.notifier).bump();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(err ?? 'Synced with Firebase!'),
                      backgroundColor: err != null ? Colors.red.shade700 : null,
                    ),
                  );
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Chip(
                visualDensity: VisualDensity.compact,
                backgroundColor: syncUser == null
                    ? const Color(0xFFD9480F)
                    : const Color(0xFF065F46),
                side: BorderSide.none,
                label: Text(
                  syncUser == null
                      ? 'Sign In'
                      : (pendingSync == 0 ? 'Synced' : '$pendingSync Pending'),
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
                avatar: Icon(
                  syncUser == null
                      ? Icons.cloud_off
                      : (pendingSync == 0
                          ? Icons.cloud_done
                          : Icons.cloud_upload),
                  size: 15,
                  color: Colors.white,
                ),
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
          IconButton(
            tooltip: 'Switch User',
            icon: const Icon(Icons.logout),
            onPressed: () {
              ref.read(currentPosUserProvider.notifier).setUser(null);
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(builder: (_) => const PosLoginScreen()),
              );
            },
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
            label: BilingualLabels.navPos,
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: BilingualLabels.navOrders,
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet),
            label: BilingualLabels.navKhata,
          ),
        ],
      ),
    );
  }
}
