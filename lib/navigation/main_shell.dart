import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // 👈 Needed for SystemNavigator.pop()
import 'package:student_companion/screens/dashboard_screen.dart';
import 'package:student_companion/screens/my_classes_screen.dart';
import 'package:student_companion/screens/academics_screen.dart';
import 'package:student_companion/screens/ai_helper_screen.dart'; // 👈 AI Helper Screen Import
import '../services/material_service.dart';

class MainShell extends StatefulWidget {
  final MaterialService materialService;
  const MainShell({super.key, required this.materialService});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;

  // 🔑 Navigator keys for each tab to track sub-screen back stacks
  final Map<int, GlobalKey<NavigatorState>> _navigatorKeys = {
    0: GlobalKey<NavigatorState>(),
    1: GlobalKey<NavigatorState>(),
    2: GlobalKey<NavigatorState>(),
    3: GlobalKey<NavigatorState>(),
  };

  void _switchTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    // List of main tab screens wrapped in individual Navigators
    final List<Widget> screens = [
      // Index 0: Home / Dashboard
      Navigator(
        key: _navigatorKeys[0],
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (context) => DashboardScreen(
            materialService: widget.materialService,
            onNavigateToMyClasses: () => _switchTab(1),
          ),
        ),
      ),

      // Index 1: My Classes
      Navigator(
        key: _navigatorKeys[1],
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (context) =>
              MyClassesScreen(onBackToHome: () => _switchTab(0)),
        ),
      ),

      // Index 2: Academics
      Navigator(
        key: _navigatorKeys[2],
        onGenerateRoute: (routeSettings) {
          return MaterialPageRoute(
            builder: (context) => AcademicsScreen(
              onBackToHome: () => _switchTab(0),
              materialService: widget.materialService,
            ),
          );
        },
      ),

      // Index 3: AI Helper
      Navigator(
        key: _navigatorKeys[3],
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (context) => const AIHelperScreen(),
        ),
      ),
    ];

    return PopScope(
      canPop: false, // Intercept all back presses to handle sub-stacks manually
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;

        // 1. Check if current active tab has sub-screens to pop first
        final currentNavigator = _navigatorKeys[_selectedIndex]?.currentState;
        if (currentNavigator != null && currentNavigator.canPop()) {
          currentNavigator.pop();
          return;
        }

        // 2. If no sub-screens exist and we're not on Home tab, return to Home
        if (_selectedIndex != 0) {
          _switchTab(0);
          return;
        }

        // 3. On Home tab with no sub-screens open -> Exit the app
        SystemNavigator.pop();
      },
      child: Scaffold(
        body: IndexedStack(index: _selectedIndex, children: screens),
        // 🔑 Hides bottom bar when AI Helper (Index 3) is selected
        bottomNavigationBar: _selectedIndex == 3
            ? null
            : Container(
                color: const Color(
                  0xFFDCDCDC,
                ), // Match your mock bottom bar background
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                child: SafeArea(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildBottomNavItem(0, Icons.home, 'Home'),
                      _buildBottomNavItem(1, Icons.calendar_month, 'My Classes'),
                      _buildBottomNavItem(2, Icons.library_books, 'Academics'),
                      _buildBottomNavItem(3, Icons.smart_toy, 'AI Helper'),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // Refactored bottom bar item helper using active index state
  Widget _buildBottomNavItem(int index, IconData icon, String label) {
    final bool isSelected = _selectedIndex == index;

    return GestureDetector(
      onTap: () => _switchTab(index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFFE2CBB4) : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              icon,
              size: 24,
              color: isSelected
                  ? const Color(0xFF2B2119)
                  : const Color(0xFF665A4E),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected
                  ? const Color(0xFF2B2119)
                  : const Color(0xFF665A4E),
            ),
          ),
        ],
      ),
    );
  }
}