import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../data/local/pos_database.dart';
import '../data/pos_repository.dart';
import '../firebase_options.dart';
import '../models/pos_models.dart';
import 'web_storage_stub.dart' if (dart.library.js_interop) 'web_storage_web.dart';

class OwnerSession {
  final String uid;
  final String email;
  const OwnerSession({required this.uid, required this.email});
}

class SyncService {
  SyncService(this._db);

  final PosRepository _db;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  bool _isSyncing = false;

  static OwnerSession? webSessionOverride;
  static final StreamController<OwnerSession?> _sessionCtrl =
      StreamController<OwnerSession?>.broadcast();

  static Stream<OwnerSession?> get sessionChanges => _sessionCtrl.stream;

  static void restoreWebSession() {
    if (!kIsWeb) return;
    final saved = readWebSessionStorage();
    if (saved != null) {
      webSessionOverride = OwnerSession(uid: saved.$1, email: saved.$2);
    }
  }

  User? get currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  OwnerSession? get activeSession {
    final u = currentUser;
    if (u != null) return OwnerSession(uid: u.uid, email: u.email ?? '');
    return webSessionOverride;
  }

  bool get isAuthenticated => activeSession != null;

  Future<void> configureFromSettings(AppSettings settings) async {}

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    if (kIsWeb) {
      return _restAuth(
        endpoint: 'accounts:signInWithPassword',
        email: email.trim(),
        password: password,
      );
    }
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await syncShopProfile(await _db.getSettings());
      await flushOutbox();
      return null;
    } on FirebaseAuthException catch (e) {
      return e.code == 'operation-not-allowed'
          ? 'Enable Email/Password sign-in in Firebase Console -> Authentication -> Sign-in method.'
          : (e.message ?? e.code);
    } catch (e) {
      if (kIsWeb) {
        return _restAuth(
          endpoint: 'accounts:signInWithPassword',
          email: email.trim(),
          password: password,
        );
      }
      return e.toString();
    }
  }

  Future<String?> registerOwner({
    required String email,
    required String password,
  }) async {
    if (kIsWeb) {
      return _restAuth(
        endpoint: 'accounts:signUp',
        email: email.trim(),
        password: password,
      );
    }
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await syncShopProfile(await _db.getSettings());
      await flushOutbox();
      return null;
    } on FirebaseAuthException catch (e) {
      return e.code == 'operation-not-allowed'
          ? 'Enable Email/Password sign-in in Firebase Console -> Authentication -> Sign-in method.'
          : (e.message ?? e.code);
    } catch (e) {
      if (kIsWeb) {
        return _restAuth(
          endpoint: 'accounts:signUp',
          email: email.trim(),
          password: password,
        );
      }
      return e.toString();
    }
  }

  static Future<String?> restAuthFallback({
    required bool isRegister,
    required String email,
    required String password,
  }) =>
      _restAuth(
        endpoint: isRegister ? 'accounts:signUp' : 'accounts:signInWithPassword',
        email: email.trim(),
        password: password,
      );

  static Future<String?> _restAuth({
    required String endpoint,
    required String email,
    required String password,
  }) async {
    try {
      final apiKey = DefaultFirebaseOptions.web.apiKey;
      final uri = Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/$endpoint?key=$apiKey',
      );
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
          'returnSecureToken': true,
        }),
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['localId'] != null) {
        final uid = body['localId'] as String;
        final resolvedEmail = (body['email'] as String?) ?? email;
        webSessionOverride = OwnerSession(uid: uid, email: resolvedEmail);
        saveWebSessionStorage(uid, resolvedEmail);
        _sessionCtrl.add(webSessionOverride);
        return null;
      }
      final msg =
          (body['error'] as Map<String, dynamic>?)?['message']?.toString() ??
              'Authentication failed (${res.statusCode})';
      if (msg == 'OPERATION_NOT_ALLOWED') {
        return 'Enable Email/Password sign-in in Firebase Console -> Authentication -> Sign-in method.';
      }
      return msg;
    } catch (e) {
      return e.toString();
    }
  }

  static Future<void> signOutGlobal() async {
    webSessionOverride = null;
    clearWebSessionStorage();
    _sessionCtrl.add(null);
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }

  Future<void> signOut() => signOutGlobal();

  Future<void> syncShopProfile(AppSettings settings) async {
    final session = activeSession;
    if (session == null) return;
    try {
      await FirebaseFirestore.instance.collection('shops').doc(session.uid).set({
        'owner_uid': session.uid,
        'owner_email': session.email,
        'shop_name': settings.shopName,
        'shop_address': settings.shopAddress,
        'shop_phone': settings.shopPhone,
        'receipt_footer': settings.receiptFooter,
        'tax_percent': settings.taxPercent,
        'track_inventory_enabled': settings.trackInventoryEnabled,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  void startListening(void Function() onSyncCompleted) {
    _connSub?.cancel();
    try {
      _connSub = Connectivity().onConnectivityChanged.listen((results) async {
        final online = results.any((r) => r != ConnectivityResult.none);
        if (online) {
          await flushOutbox();
          onSyncCompleted();
        }
      });
    } catch (_) {}
  }

  void dispose() {
    _connSub?.cancel();
  }

  Future<bool> checkOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  Future<String?> flushOutbox() async {
    if (_db is! PosDatabase) return null;
    if (_isSyncing) return null;
    final session = activeSession;
    if (session == null) {
      return 'Sign in to Owner Cloud Account in Settings to sync';
    }
    final online = await checkOnline();
    if (!online) return 'Offline';

    _isSyncing = true;
    String? lastErr;
    try {
      await syncShopProfile(await _db.getSettings());
      final shopRef =
          FirebaseFirestore.instance.collection('shops').doc(session.uid);
      final pending = await _db.getPendingOutbox(limit: 500);
      for (final row in pending) {
        final id = row['id'] as String;
        final table = row['table_name'] as String;
        final recordId = row['record_id'] as String;
        final op = row['operation'] as String;
        final payload =
            jsonDecode(row['payload_json'] as String) as Map<String, dynamic>;

        try {
          final docRef = shopRef.collection(table).doc(recordId);
          if (op == 'delete') {
            await docRef.delete();
          } else {
            await docRef.set(payload, SetOptions(merge: true));
          }
          await _db.markOutboxSynced(id);
        } catch (e) {
          await _db.markOutboxFailed(id);
          lastErr = e.toString();
        }
      }
      await _pullFromCloud(shopRef);
      return lastErr;
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _pullFromCloud(
    DocumentReference<Map<String, dynamic>> shopRef,
  ) async {
    if (_db is! PosDatabase) return;
    try {
      final shopSnap = await shopRef.get();
      const tables = [
        'categories',
        'menu_items',
        'item_variants',
        'customers',
        'staff_members',
        'cash_entries',
        'pos_users',
        'orders',
        'order_items',
        'payments',
        'credit_ledger',
      ];
      final collections = <String, List<Map<String, dynamic>>>{};
      for (final t in tables) {
        final snap = await shopRef.collection(t).get();
        collections[t] = snap.docs.map((d) => d.data()).toList();
      }
      await _db.applyCloudSnapshot(
        shopDoc: shopSnap.data(),
        collections: collections,
      );
    } catch (_) {}
  }
}
