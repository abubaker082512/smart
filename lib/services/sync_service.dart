import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../data/local/pos_database.dart';
import '../data/pos_repository.dart';
import '../models/pos_models.dart';

class SyncService {
  SyncService(this._db);

  final PosRepository _db;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  bool _isSyncing = false;

  User? get currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool get isAuthenticated => currentUser != null;

  Future<void> configureFromSettings(AppSettings settings) async {
    // Firebase uses google-services.json + FirebaseAuth.currentUser.
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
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
      return e.toString();
    }
  }

  Future<String?> registerOwner({
    required String email,
    required String password,
  }) async {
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
      return e.toString();
    }
  }

  Future<void> signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }

  Future<void> syncShopProfile(AppSettings settings) async {
    final user = currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance.collection('shops').doc(user.uid).set({
        'owner_uid': user.uid,
        'owner_email': user.email ?? '',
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
    } catch (_) {
      // Ignore in headless/test environments without platform channels.
    }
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
    final user = currentUser;
    if (user == null) return 'Sign in to Owner Cloud Account in Settings to sync';
    final online = await checkOnline();
    if (!online) return 'Offline';

    _isSyncing = true;
    String? lastErr;
    try {
      await syncShopProfile(await _db.getSettings());
      final shopRef =
          FirebaseFirestore.instance.collection('shops').doc(user.uid);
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
      return lastErr;
    } finally {
      _isSyncing = false;
    }
  }
}
