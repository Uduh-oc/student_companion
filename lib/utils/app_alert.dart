import 'package:flutter/material.dart';

class AppAlert {
  // Displays a modern, floating slate-gray error alert card at the bottom of the screen.
  static void showError(BuildContext context, String message) {
    // 1. Define our distinct structural gray palette
    const Color charcoalBg = Color(0xFF222426);
    const Color aluminumBorder = Color(0xFF43474B);

    // 2. Clear any active notifications so alerts don't stack up awkwardly
    ScaffoldMessenger.of(context).clearSnackBars();

    // 3. Construct the customized floating overlay card
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent, // Handled by our custom decorated container
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 24.0, left: 16.0, right: 16.0),
        duration: const Duration(seconds: 4),

        // // 👇 This gives it a punchier, snappier slide-up transition curve
        // animation: CurvedAnimation(
        //   parent: AnimationController(
        //     duration: const Duration(milliseconds: 400), // Snappy entrance speed
        //     vsync: Navigator.of(context),
        //   )..forward(),
        //   curve: Curves.fastOutSlowIn, // Aggressive start, smooth decelerated landing
        // ),

        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
          decoration: BoxDecoration(
            color: charcoalBg.withOpacity(0.86),
            borderRadius: BorderRadius.circular(16.0),
            border: Border.all(color: aluminumBorder, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              // Clear systemic warning icon indicator
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.white70,
                size: 22,
              ),
              const SizedBox(width: 14),
              // Dynamic message payload text
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}