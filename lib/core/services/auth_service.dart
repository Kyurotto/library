import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:library_app/core/models/app_user.dart';

/// Abstraction for authentication so UI and tests are decoupled from Firebase SDK globals.
abstract class AuthService {
  bool get isFirebaseConnected;
  Stream<AppUser?> authStateChanges();

  Future<AppUser> signIn({
    required String email,
    required String password,
  });

  Future<AppUser> register({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
  });

  Future<void> signOut();
}

/// Production authentication service backed by Firebase Auth and Cloud Firestore.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  static const Map<String, ({String password, String displayName, UserRole role})>
      _builtInStaffAccounts = {
    'librarian@ntc.edu.ph': (
      password: 'password123',
      displayName: 'Librarian User',
      role: UserRole.librarian,
    ),
    'manager@ntc.edu.ph': (
      password: 'password123',
      displayName: 'Library Manager',
      role: UserRole.libraryManager,
    ),
  };

  @override
  bool get isFirebaseConnected => true;

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user == null) return null;
      return await _loadOrCreateUserProfile(user);
    });
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-not-found',
          message: 'No user account returned after sign-in.',
        );
      }
      return await _loadOrCreateUserProfile(user);
    } on FirebaseAuthException catch (e) {
      final builtIn = _builtInStaffAccounts[normalizedEmail];
      if (builtIn != null &&
          builtIn.password == password &&
          (e.code == 'user-not-found' || e.code == 'invalid-credential')) {
        return register(
          email: normalizedEmail,
          password: password,
          displayName: builtIn.displayName,
          role: builtIn.role,
        );
      }
      rethrow;
    }
  }

  @override
  Future<AppUser> register({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'registration-failed',
        message: 'Unable to create user account.',
      );
    }

    await user.updateDisplayName(displayName.trim());

    final profile = AppUser(
      uid: user.uid,
      email: email.trim(),
      displayName: displayName.trim(),
      role: role,
    );

    await _firestore.collection('users').doc(user.uid).set({
      ...profile.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    return profile;
  }

  @override
  Future<void> signOut() => _auth.signOut();

  Future<AppUser> _loadOrCreateUserProfile(User user) async {
    final docRef = _firestore.collection('users').doc(user.uid);
    final snapshot = await docRef.get();
    if (snapshot.exists && snapshot.data() != null) {
      return AppUser.fromMap(user.uid, snapshot.data()!);
    }

    final fallback = AppUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName ?? 'Library User',
      role: UserRole.student,
    );
    await docRef.set({
      ...fallback.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return fallback;
  }
}

/// Local in-memory auth fallback used only when Firebase is not yet configured
/// (e.g. before adding firebase_options.dart) or in widget tests.
class LocalPreviewAuthService implements AuthService {
  final StreamController<AppUser?> _controller =
      StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  @override
  bool get isFirebaseConnected => false;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final trimmed = email.trim().toLowerCase();
    final role = trimmed.contains('librarian')
        ? UserRole.librarian
        : trimmed.contains('manager')
            ? UserRole.libraryManager
            : UserRole.student;

    final user = AppUser(
      uid: 'preview-${trimmed.hashCode}',
      email: email.trim(),
      displayName: role.label,
      role: role,
    );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<AppUser> register({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
  }) async {
    final user = AppUser(
      uid: 'preview-${email.trim().hashCode}',
      email: email.trim(),
      displayName: displayName.trim(),
      role: role,
    );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }
}
