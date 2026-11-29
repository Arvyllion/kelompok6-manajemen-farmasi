import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:pharmadex/firebase_options.dart';
import 'package:pharmadex/screens/splash_screen.dart';
import 'package:pharmadex/services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await NotificationService.init();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.home});

  final Widget? home;

  static const Color _lightPrimaryBlue = Color(0xFF1565C0);
  static const Color _lightSecondaryBlue = Color(0xFF1E88E5);
  static const Color _darkPrimaryBlue = Color(0xFF3B82F6);
  static const Color _darkBackground = Color(0xFF050A14);
  static const Color _darkSurface = Color(0xFF0D1526);
  static const Color _darkSurfaceHigh = Color(0xFF132038);

  static ThemeData buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = isDark
        ? const ColorScheme.dark(
            primary: _darkPrimaryBlue,
            onPrimary: Colors.white,
            primaryContainer: Color(0xFF1E3A5F),
            onPrimaryContainer: Color(0xFFDBEAFE),
            secondary: Color(0xFF60A5FA),
            onSecondary: Color(0xFF050A14),
            surface: _darkSurface,
            onSurface: Color(0xFFF1F5F9),
            onSurfaceVariant: Color(0xFF94A3B8),
            surfaceContainerHighest: _darkSurfaceHigh,
            outline: Color(0xFF1E3A5F),
          )
        : const ColorScheme.light(
            primary: _lightPrimaryBlue,
            onPrimary: Colors.white,
            primaryContainer: Color(0xFFDBEAFE),
            onPrimaryContainer: Color(0xFF0F294A),
            secondary: _lightSecondaryBlue,
            onSecondary: Colors.white,
            surface: Colors.white,
            onSurface: Color(0xFF0F172A),
            onSurfaceVariant: Color(0xFF475569),
            surfaceContainerHighest: Color(0xFFEFF6FF),
            outline: Color(0xFFBFDBFE),
          );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isDark ? _darkBackground : const Color(0xFFF8FAFF),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: isDark ? _darkSurface : Colors.white,
        foregroundColor: colorScheme.onSurface,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? _darkSurface : Colors.white,
        indicatorColor: colorScheme.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colorScheme.primary);
          }
          return IconThemeData(color: colorScheme.onSurfaceVariant);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: colorScheme.primary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            );
          }
          return TextStyle(
            color: colorScheme.onSurfaceVariant,
            fontSize: 12,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: isDark ? _darkSurface : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.45)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pharmadex',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: home ?? const SplashScreen(),
    );
  }
}
