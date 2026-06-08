import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  // Stream perubahan status login
  static Stream<User?> get authStateChanges => _auth.authStateChanges();

  // User yang sedang login
  static User? get currentUser => _auth.currentUser;

  // UID user yang sedang login
  static String? get currentUid => _auth.currentUser?.uid;

  /// Daftar akun baru dengan email & password
  static Future<UserCredential> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    // Simpan nama user ke profile Firebase Auth
    await credential.user?.updateDisplayName(displayName.trim());

    // Simpan profil user ke Realtime Database
    if (credential.user != null) {
      await FirebaseDatabase.instance
          .ref('users/${credential.user!.uid}/profile')
          .set({
        'displayName': displayName.trim(),
        'email': email.trim(),
        'createdAt': DateTime.now().toIso8601String(),
      });
    }

    return credential;
  }

  /// Login dengan email & password
  static Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    return await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Logout
  static Future<void> signOut() async {
    await _auth.signOut();
  }

  /// Ambil display name user aktif
  static String get displayName {
    return _auth.currentUser?.displayName ?? 'Pengguna';
  }

  /// Ambil email user aktif
  static String get email {
    return _auth.currentUser?.email ?? '';
  }

  /// Inisial nama (untuk avatar)
  static String get initials {
    final name = _auth.currentUser?.displayName ?? '';
    if (name.isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name[0].toUpperCase();
  }
}
