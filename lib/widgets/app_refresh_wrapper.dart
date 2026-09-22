import 'package:flutter/material.dart';

class AppRefreshWrapper extends StatelessWidget {
  // The specific async execution function passed by the active page to refetch data
  final Future<void> Function() onRefresh;

  // The scrollable element layout tree inside the page
  final Widget child;

  final Color? indicatorColor;
  final Color? backgroundColor;

  const AppRefreshWrapper({
    super.key,
    required this.onRefresh,
    required this.child,
    this.indicatorColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    // Brand design fallbacks
    const Color brandPrimaryRed = Color(0xFFC62828);

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: indicatorColor ?? brandPrimaryRed,
      backgroundColor: backgroundColor ?? Colors.white,
      strokeWidth: 2.5,
      displacement: 40, // How far down the spinner drops from top boundary
      child: child,
    );
  }
}