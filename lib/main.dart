import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:pharmadex/firebase_options.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/navigation/auth_wrapper.dart';
import 'package:pharmadex/services/notification_service.dart';
import 'package:pharmadex/theme/app_colors.dart';

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.uiScaleFactor = 1.0,
  });

  final ThemeMode themeMode;
  final double uiScaleFactor;

  @override
  bool operator ==(Object other) =>
      other is AppPreferences &&
      other.themeMode == themeMode &&
      other.uiScaleFactor == uiScaleFactor;

  @override
  int get hashCode => Object.hash(themeMode, uiScaleFactor);
}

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

  static final ValueNotifier<AppPreferences> preferencesNotifier =
      ValueNotifier<AppPreferences>(const AppPreferences());

  static void applyUserPreferences(UserModel user) {
    final next = AppPreferences(
      themeMode: user.isDarkTheme ? ThemeMode.dark : ThemeMode.light,
      uiScaleFactor: user.uiScaleFactor,
    );
    if (preferencesNotifier.value != next) {
      preferencesNotifier.value = next;
    }
  }

  static void resetPreferences() {
    const defaults = AppPreferences();
    if (preferencesNotifier.value != defaults) {
      preferencesNotifier.value = defaults;
    }
  }

  static ThemeData buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = isDark
        ? const ColorScheme.dark(
            primary: AppColors.primaryDark,
            onPrimary: Colors.white,
            primaryContainer: Color(0xFF1E3A5F),
            onPrimaryContainer: Color(0xFFDBEAFE),
            secondary: Color(0xFF60A5FA),
            onSecondary: AppColors.darkBackground,
            surface: AppColors.darkSurface,
            onSurface: AppColors.darkText,
            onSurfaceVariant: AppColors.darkMuted,
            surfaceContainerHighest: AppColors.darkSurfaceHigh,
            outline: AppColors.darkBorder,
          )
        : const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            primaryContainer: Color(0xFFDBEAFE),
            onPrimaryContainer: Color(0xFF1E3A8A),
            secondary: Color(0xFF3B82F6),
            onSecondary: Colors.white,
            surface: AppColors.lightSurface,
            onSurface: AppColors.lightText,
            onSurfaceVariant: AppColors.lightMuted,
            surfaceContainerHighest: AppColors.primarySoft,
            outline: AppColors.lightBorder,
          );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        backgroundColor: isDark
            ? AppColors.darkSurface
            : AppColors.lightSurface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark
            ? AppColors.darkSurface
            : AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        indicatorColor: colorScheme.primaryContainer.withValues(
          alpha: isDark ? 0.8 : 0.75,
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colorScheme.primary, size: 22);
          }
          return IconThemeData(color: colorScheme.onSurfaceVariant, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: colorScheme.primary,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            );
          }
          return TextStyle(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
            fontSize: 11,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        elevation: isDark ? 0 : 1.5,
        shadowColor: const Color(0xFF0F172A).withValues(alpha: 0.08),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: colorScheme.outline.withValues(alpha: isDark ? 0.45 : 0.35),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: colorScheme.outline),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkSurfaceHigh : const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.8),
        ),
        errorStyle: TextStyle(
          color: isDark ? const Color(0xFFFCA5A5) : AppColors.danger,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
        errorMaxLines: 2,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppPreferences>(
      valueListenable: preferencesNotifier,
      builder: (context, prefs, _) {
        return MaterialApp(
          title: 'Pharmadex',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: prefs.themeMode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(prefs.uiScaleFactor),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: home ?? const AuthWrapper(),
        );
      },
    );
  }
}
