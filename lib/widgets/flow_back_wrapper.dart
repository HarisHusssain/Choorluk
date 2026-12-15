import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:flutter/material.dart';

class FlowBackWrapper extends StatelessWidget {
  final Widget child;
  final bool isHomeRoot;
  final VoidCallback? onFallbackToHome;

  const FlowBackWrapper({
    super.key,
    required this.child,
    this.isHomeRoot = false,
    this.onFallbackToHome,
  });

  static void handleBack(
      BuildContext context, {
        bool isHomeRoot = false,
        VoidCallback? onFallbackToHome,
      }) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }

    final mainNav =
    context.findAncestorStateOfType<MainNavigationScreenState>();
    if (mainNav != null && !isHomeRoot) {
      if (onFallbackToHome != null) {
        onFallbackToHome();
      } else {
        mainNav.selectTab(0);
      }
      return;
    }

    if (isHomeRoot) {
      return;
    }

    if (onFallbackToHome != null) {
      onFallbackToHome();
    } else {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const MainNavigationScreen(initialIndex: 0),
        ),
            (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: isHomeRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isHomeRoot) {
          handleBack(
            context,
            isHomeRoot: isHomeRoot,
            onFallbackToHome: onFallbackToHome,
          );
        }
      },
      child: child,
    );
  }
}