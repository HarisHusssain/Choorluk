import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const ChoorlukApp());
}

class ChoorlukApp extends StatelessWidget {
  const ChoorlukApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CHOORLUK.',
      debugShowCheckedModeBanner: false,
      theme: ChoorlukTheme.light(),
      darkTheme: ChoorlukTheme.dark(),
      themeMode: ThemeMode.light,
      home: const MainNavigationScreen(),
    );
  }
}