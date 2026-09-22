import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:student_companion/models/academic_material.dart';
import 'package:student_companion/screens/my_materials_screen.dart';
import '../services/material_service.dart';
import '../screens/material_viewer_screen.dart';
import '../screens/study_planner_screen.dart';

// ============================================================================
// TEMPORARY MOCK MODELS (UI ONLY)
// ============================================================================
class PinnedMaterial {
  final String id;
  final String title;
  final bool isPastQuestion;

  const PinnedMaterial({
    required this.id,
    required this.title,
    this.isPastQuestion = false,
  });
}

class StudyStatistics {
  final int completedSessions;
  final int totalSessions;
  final int completedHours;
  final int totalHours;
  final int newMaterialsUploaded;
  final int aiAssistedReviews;

  const StudyStatistics({
    required this.completedSessions,
    required this.totalSessions,
    required this.completedHours,
    required this.totalHours,
    required this.newMaterialsUploaded,
    required this.aiAssistedReviews,
  });
}

// ============================================================================
// ACADEMICS SCREEN WIDGET
// ============================================================================
class AcademicsScreen extends StatefulWidget {
  final MaterialService? materialService;
  final VoidCallback? onBackToHome;

  const AcademicsScreen({
    super.key,
    this.onBackToHome,
    this.materialService,
  });

  @override
  State<AcademicsScreen> createState() => _AcademicsScreenState();
}

class _AcademicsScreenState extends State<AcademicsScreen> {
  // --------------------------------------------------------------------------
  // DATA SETUP
  // --------------------------------------------------------------------------
  List<AcademicMaterial> _pinnedMaterials = [];
  bool _isLoadingPinned = true;
  
  @override
  void initState() {
    super.initState();
    _loadPinnedMaterials();
  }
  
  Future<void> _loadPinnedMaterials() async {
    setState(() {
      _isLoadingPinned = true;
    });

    try {
      final pinned = await widget.materialService?.getPinnedMaterials() ?? [];
      if (mounted) {
        setState(() {
          _pinnedMaterials = pinned;
          _isLoadingPinned = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingPinned = false;
        });
      }
    }
  }

  // Colors matching theme palette
  static const Color cardPeach = Color(0xFFF3D5B5);
  static const Color tileGrey = Color(0xFFE5E8EF);
  static const Color textDarkBrown = Color(0xFF2B2119);
  static const Color textWarmBrown = Color(0xFFB88E65);
  static const Color textSubtleBrown = Color(0xFF8A623A);
  static const Color progressFillBrown = Color(0xFF8A592B);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFEFEF),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Header
              _buildHeader(context),
              const SizedBox(height: 24),

              // 2. Primary Action Tiles (My Materials & Study Planner)
              _buildPrimaryActionTiles(context),
              const SizedBox(height: 24),

              // 3. Pinned Materials Section
              _buildPinnedMaterialsCard(context),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // UI COMPONENT BUILDERS
  // --------------------------------------------------------------------------

  /// 1. Screen Header
  Widget _buildHeader(BuildContext context) {

    final int hour = DateTime.now().hour;
    final String dynamicGreeting = hour < 12
        ? "Good Morning."
        : hour < 17
        ? "Good Afternoon."
        : "Good Evening.";
        
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            InkWell(
              onTap: widget.onBackToHome ?? () => Navigator.maybePop(context),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cardPeach.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 20, 
                  color: textDarkBrown,
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Academics',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: textWarmBrown,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        Text(
          dynamicGreeting,
          style: const TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            color: Color(0xFF9E7E5D),
          ),
        ),
        const SizedBox(height: 4,),
      ],
    );
  }

  /// 2. Primary Action Cards
  Widget _buildPrimaryActionTiles(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _buildBigActionCard(
            label: "My Materials",
            icon: const Icon(Symbols.book_2_rounded, fill: 1, size: 100),
            onTap: () => _navigateTo(
              context, 
              MyMaterialsScreen(materialService: widget.materialService),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildBigActionCard(
            label: "Study Planner",
            icon: const Icon(Symbols.interactive_space_rounded, fill: 1, size: 100),
            onTap: () => _navigateTo(context, const StudyPlannerScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildBigActionCard({
    required String label,
    required Widget icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              color: cardPeach,
              borderRadius: BorderRadius.circular(20),
            ),
            child: icon,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: textDarkBrown,
            ),
          ),
        ],
      ),
    );
  }

  /// 3. Pinned Materials Card
  Widget _buildPinnedMaterialsCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardPeach,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                "Pinned Materials",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textDarkBrown,
                ),
              ),
              Icon(Symbols.pinboard_rounded, fill: 1, size: 24, color: textDarkBrown),
            ],
          ),
          const SizedBox(height: 14),

          // 🔄 1. LOADING STATE
          if (_isLoadingPinned)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20.0),
              child: Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(textDarkBrown),
                ),
              ),
            )

          // 📌 2. EMPTY STATE
          else if (_pinnedMaterials.isEmpty)
            _buildEmptyPinnedState()

          // 📄 3. LIVE PINNED ITEMS LIST
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pinnedMaterials.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = _pinnedMaterials[index];
                final isPastQuestion = item.category.toString().toLowerCase().contains('question');

                return GestureDetector(
                  onTap: () {
                    MaterialViewerScreen.launch(
                      context,
                      material: item,
                      materialService: widget.materialService,
                    );
                  },
                  child: _buildMaterialTile(
                    title: item.fileName,
                    isPastQuestion: isPastQuestion,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyPinnedState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(
              Icons.push_pin_outlined,
              size: 32,
              color: textDarkBrown,
            ),
            SizedBox(height: 8),
            Text(
              'No pinned items yet',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textDarkBrown,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Reusable material tile (Grey pill style inside cards)
  Widget _buildMaterialTile({
    required String title,
    required bool isPastQuestion,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tileGrey,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            child: Icon(
              isPastQuestion ? Icons.quiz_rounded : Icons.library_books_rounded,
              fill: 1,
              size: 32,
              color: textDarkBrown,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: textDarkBrown,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Navigation Helper
  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }
}
