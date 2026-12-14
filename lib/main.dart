import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const ChoorlukApp());
}

class ChoorlukApp extends StatelessWidget {
  const ChoorlukApp({super.key});

  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);

  @override
  Widget build(BuildContext context) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: primaryRed,
      primary: primaryRed,
      onPrimary: Colors.white,
      secondary: darkCharcoal,
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: darkCharcoal,
    );

    return MaterialApp(
      title: 'CHOORLUK.',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: bgCream,
        colorScheme: baseScheme,
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: primaryRed,
          selectionColor: primaryRed.withValues(alpha: 0.2),
          selectionHandleColor: primaryRed,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryRed,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.grey.shade300,
            disabledForegroundColor: Colors.grey.shade600,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: darkCharcoal,
          contentTextStyle: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        timePickerTheme: TimePickerThemeData(
          backgroundColor: bgCream,
          dialHandColor: primaryRed,
          dialBackgroundColor: Colors.white,
          hourMinuteColor: primaryRed.withValues(alpha: 0.12),
          hourMinuteTextColor: darkCharcoal,
          dayPeriodColor: primaryRed.withValues(alpha: 0.15),
          dayPeriodTextColor: darkCharcoal,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}