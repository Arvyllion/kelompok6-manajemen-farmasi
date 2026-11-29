import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:pharmadex/main.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/navigation/main_navigation.dart';
import 'package:pharmadex/screens/guest_page.dart';
import 'package:pharmadex/screens/login_page.dart';
import 'package:pharmadex/services/auth_service.dart';
import 'package:pharmadex/services/user_service.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final _authService = AuthService();
  final _userService = UserService();
  String? _bootstrappedUid;

  void _ensureProfileOnce(User user) {
    if (_bootstrappedUid == user.uid) return;
    _bootstrappedUid = user.uid;
    _authService.ensureUserProfile(user);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final firebaseUser = authSnapshot.data;
        if (firebaseUser == null) {
          _bootstrappedUid = null;
          return const LoginPage();
        }

        _ensureProfileOnce(firebaseUser);

        return StreamBuilder<UserModel?>(
          stream: _userService.watchUser(firebaseUser.uid),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting &&
                !userSnapshot.hasData) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final currentUser =
                userSnapshot.data ??
                UserModel(
                  uid: firebaseUser.uid,
                  name: firebaseUser.displayName ?? 'Pengguna Baru',
                  role: 'guest',
                  hasAdmin: false,
                  contact: firebaseUser.email ?? '',
                );

            final theme = MyApp.buildTheme(
              currentUser.isDarkTheme ? Brightness.dark : Brightness.light,
            );

            return Theme(
              data: theme,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(currentUser.uiScaleFactor),
                ),
                child: currentUser.isGuest
                    ? const GuestPage()
                    : MainNavigation(
                        currentUser: currentUser,
                        photoUrl: firebaseUser.photoURL,
                      ),
              ),
            );
          },
        );
      },
    );
  }
}
