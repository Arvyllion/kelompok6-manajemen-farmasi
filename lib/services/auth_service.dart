import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/user_service.dart';

class AuthService {
  AuthService({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    UserService? userService,
  }) : _authOverride = auth,
       _googleSignInOverride = googleSignIn,
       _userService = userService ?? UserService();

  final FirebaseAuth? _authOverride;
  final GoogleSignIn? _googleSignInOverride;
  final UserService _userService;
  bool _initialized = false;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  GoogleSignIn get _googleSignIn =>
      _googleSignInOverride ?? GoogleSignIn.instance;

  Future<User?> loginWithGoogle() async {
    try {
      if (!_initialized) {
        await _googleSignIn.initialize();
        _initialized = true;
      }
      final googleAccount = await _googleSignIn.authenticate();
      final googleAuth = googleAccount.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;
      if (user != null) {
        await ensureUserProfile(user);
      }
      return user;
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth Error: ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Login dibatalkan atau terjadi kesalahan: $e');
      return null;
    }
  }

  /// Membuat dokumen profil di `users/{uid}` jika pengguna baru pertama masuk.
  Future<void> ensureUserProfile(User user) async {
    final existing = await _userService.getUser(user.uid);
    if (existing != null) return;

    await _userService.createUser(
      UserModel(
        uid: user.uid,
        name: (user.displayName?.trim().isNotEmpty ?? false)
            ? user.displayName!.trim()
            : 'Pengguna Baru',
        role: 'guest',
        hasAdmin: false,
        contact: user.email ?? '',
      ),
    );
  }

  Future<void> logout() async {
    try {
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Google signOut dilewati: $e');
    }
    await _auth.signOut();
  }
}
