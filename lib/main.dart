import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/welcome_screen.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool hasSeenWelcome = false;
  try {
    final prefs = SharedPreferencesAsync();
    hasSeenWelcome = await prefs.getBool(WelcomeScreen.seenKey) ?? false;
  } catch (_) {
    hasSeenWelcome = false;
  }

  runApp(ChoorlukApp(hasSeenWelcome: hasSeenWelcome));
}

class ChoorlukApp extends StatelessWidget {
  final bool hasSeenWelcome;

  const ChoorlukApp({
    super.key,
    this.hasSeenWelcome = false,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CHOORLUK.',
      debugShowCheckedModeBanner: false,
      theme: ChoorlukTheme.light(),
      darkTheme: ChoorlukTheme.dark(),
      themeMode: ThemeMode.light,
      home: hasSeenWelcome
          ? const MainNavigationScreen(initialIndex: 0)
          : const WelcomeScreen(),
    );
  }
}
