import 'dart:async';
import 'package:flutter/material.dart';
import 'package:student_companion/models/timetable_models.dart';
import 'package:student_companion/services/class_service.dart';
import 'package:student_companion/widgets/class_details_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MyClassesScreen extends StatefulWidget {
  final String? studentDepartment;
  final int? studentLevel;
  final VoidCallback? onBackToHome;

  const MyClassesScreen({
    super.key,
    this.studentDepartment,
    this.studentLevel,
    this.onBackToHome
  });

  @override
  State<MyClassesScreen> createState() => _MyClassesScreenState();
}

class _MyClassesScreenState extends State<MyClassesScreen> {
  final ClassService _classService = ClassService();
  
  MyClassesPagePackage? _package;
  bool _isPreviewLoading = false; 
  bool _isLoading = true;
  String? _currentPreviewDay;
  StreamSubscription<DateTime>? _tickerSub;

  @override
  void initState() {
    super.initState();
    _loadPackage();

    // Attach ~60s periodic ticker for dynamic progress/countdown recalculations
    _tickerSub = _classService.periodicTicker.listen((_) {
      _loadPackage(isSilent: true);
    });
  }

  @override
  void dispose() {
    _tickerSub?.cancel();
    super.dispose();
  }

Future<void> _loadPackage({String? targetDay, bool isSilent = false, bool isPreview = false}) async {
  if (!isSilent) {
    setState(() {
      if (isPreview) {
        _isPreviewLoading = true;
      } else {
        _isLoading = true;
      }
    });
  }

  String? dept = widget.studentDepartment;
  int? lvl = widget.studentLevel;

  // 1. If parameters weren't passed into the widget, fetch them directly from Firestore
  if (dept == null || lvl == null) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists) {
        final data = doc.data();
        dept ??= data?['department'] as String?;
        
        final rawLevel = data?['level'];
        if (rawLevel is int) {
          lvl ??= rawLevel;
        } else if (rawLevel != null) {
          lvl ??= int.tryParse(rawLevel.toString());
        }
      }
    }
  }

  // 2. Guaranteed non-nullable fallbacks so compileMyClassesPackage never fails
  final String finalDept = dept ?? 'Computer Science';
  final int finalLvl = lvl ?? 100;

  // 3. Pass guaranteed non-null String and int to your service
  final pkg = await _classService.compileMyClassesPackage(
    targetPreviewDay: targetDay ?? _currentPreviewDay,
    studentDepartment: finalDept,
    studentLevel: finalLvl,
  );

  if (mounted) {
    setState(() {
      _package = pkg;
      _currentPreviewDay = pkg.selectedPreviewDayName;
      _isLoading = false;
      _isPreviewLoading = false;
    });
  }
}

  void _onStepPreview({required bool next}) {
    if (_package == null || _isPreviewLoading) return;
    final newDay = _classService.getAdjacentAcademicDay(_package!.selectedPreviewDayName, next: next);
    _loadPackage(targetDay: newDay, isPreview: true);
  }

  void _openClassDetails(ScheduledClassModel classModel) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => ClassDetailsDialog(
        classModel: classModel,
        onVenueSuggestion: (selectedClass, suggestedVenue) {
          // Callback received: Parent caller handles moderation submission logic
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Venue suggestion for ${selectedClass.courseCode} submitted for review!'),
              backgroundColor: const Color(0xFF8B5E34),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: const Color(0xFFEFEFEF),
      body: SafeArea(
        child: _isLoading && _package == null
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF8B5E34)))
            : RefreshIndicator(
                onRefresh: () => _loadPackage(),
                color: const Color(0xFF8B5E34),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header & Summary Section
                      _buildTopSummarySection(),

                      const SizedBox(height: 24),

                      

                      // Section One: Today's Schedule Container
                      _buildTodayScheduleSection(),

                      const SizedBox(height: 24),

                      // Section Two: Academic Day Preview Container
                      _buildPreviewScheduleSection(),

                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // =========================================================================
  // TOP SUMMARY SECTION
  // =========================================================================
  Widget _buildTopSummarySection() {
    final pkg = _package!;
    final int progressPercent = (pkg.progressFraction * 100).round();

    final int hour = DateTime.now().hour;
    final String dynamicGreeting = hour < 12
        ? "Good Morning."
        : hour < 17
        ? "Good Afternoon."
        : "Good Evening.";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
      // Header with Back Button
      Row(
        children: [
          InkWell(
            onTap: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context); // Pops if pushed standalone via Navigator
              } else {
                widget.onBackToHome?.call();
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF3D5B5).withOpacity(0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: Color(0xFF2B2119),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'My Classes',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Color(0xFFB88E65),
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

        // Today's Progress Bar
        const Text(
          "Today's Progress",
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFFA68058),
          ),
        ),
        const SizedBox(height: 8),
        // Linear Progress Bar with Overlay Text
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 20,
            width: double.infinity,
            color: const Color(0xFFF3D5B5),
            child: Stack(
              children: [
                FractionallySizedBox(
                  widthFactor: pkg.progressFraction,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5E34),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Text(
                      '$progressPercent%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2B2119),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // SECTION ONE: TODAY'S SCHEDULE
  // =========================================================================
  Widget _buildTodayScheduleSection() {
    final pkg = _package!;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF3D5B5),
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                "Today's Schedule",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2B2119),
                ),
              ),
              Icon(Icons.calendar_today_rounded, color: Color(0xFF2B2119), size: 24),
            ],
          ),
          const SizedBox(height: 16),

          if (pkg.todayClasses.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No classes scheduled today.',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF665A4E),
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: pkg.todayClasses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final classModel = pkg.todayClasses[index];
                return _buildClassCard(classModel, isToday: true);
              },
            ),
        ],
      ),
    );
  }

  // =========================================================================
  // SECTION TWO: ACADEMIC DAY PREVIEW
  // =========================================================================
Widget _buildPreviewScheduleSection() {
  final pkg = _package!;

  return Container(
    decoration: BoxDecoration(
      color: const Color(0xFFF3D5B5),
      borderRadius: BorderRadius.circular(24),
    ),
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Navigation Header Selector
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: _isPreviewLoading ? null : () => _onStepPreview(next: false),
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: _isPreviewLoading ? const Color(0xFF665A4E).withOpacity(0.5) : const Color(0xFF2B2119),
              ),
            ),
            Expanded(
              child: Text(
                pkg.previewHeaderTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2B2119),
                ),
              ),
            ),
            IconButton(
              onPressed: _isPreviewLoading ? null : () => _onStepPreview(next: true),
              icon: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 20,
                color: _isPreviewLoading ? const Color(0xFF665A4E).withOpacity(0.5) : const Color(0xFF2B2119),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 1. SHOW LOADER WHEN FETCHING NEW PREVIEW DAY DATA
        if (_isPreviewLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Color(0xFF8B5E34),
                ),
              ),
            ),
          )
        // 2. EMPTY STATE
        else if (pkg.previewClasses.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'No classes scheduled for ${pkg.selectedPreviewDayName}.',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF665A4E),
                ),
              ),
            ),
          )
        // 3. CLASS CARDS LIST
        else
          GestureDetector(
            onHorizontalDragEnd: (details) {
              if (_isPreviewLoading) return;
              if (details.primaryVelocity != null) {
                if (details.primaryVelocity! < 0) {
                  _onStepPreview(next: true); // Swipe Left -> Next Day
                } else if (details.primaryVelocity! > 0) {
                  _onStepPreview(next: false); // Swipe Right -> Prev Day
                }
              }
            },
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: pkg.previewClasses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final classModel = pkg.previewClasses[index];
                return _buildClassCard(classModel, isToday: false);
              },
            ),
          ),
      ],
    ),
  );
}

  // =========================================================================
  // CLASS CARD WIDGET
  // =========================================================================
  Widget _buildClassCard(ScheduledClassModel item, {required bool isToday}) {
    final bool isCompleted = isToday && item.state == ClassState.completed;
    final bool isCurrent = isToday && item.state == ClassState.current;
    //plan to add a method for dynamic course name icon

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openClassDetails(item),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFE8E8E8),
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Preview Icon Indicator
              if (!isToday) ...[
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD6C3B1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.code_rounded, size: 18, color: Color(0xFF2B2119)),
                ),
                const SizedBox(width: 12),
              ],

              // Left Column: Course Title & Venue
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${item.courseCode}\n${item.courseTitle}",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2B2119),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (item.venue.contains('TBD'))
                          const Icon(Icons.help_outline_rounded, size: 15, color: Color(0xFF8B5E34))
                        else
                          const Icon(Icons.location_on_outlined, size: 15, color: Color(0xFF8B5E34)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            item.venue,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF665A4E),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              // Right Column: Time & Dynamic Badges
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatCardTime(item.startTime, item.endTime),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2B2119),
                      height: 1.2,
                    ),
                  ),
                  if (isToday) ...[
                    const SizedBox(height: 6),
                    if (isCompleted)
                      Text(
                        'Completed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[600],
                        ),
                      )
                    else if (isCurrent)
                      const Text(
                        'Active Now',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF8B5E34),
                        ),
                      ),
                  ],
                ],
              ),

              // Right Status Badges for Today's Schedule
              if (isToday) ...[
                const SizedBox(width: 10),
                if (isCompleted)
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2B2119),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.check_rounded, color: Colors.white, size: 20),
                  )
                else if (isCurrent)
                  Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2B2119),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.access_time_filled_rounded, color: Colors.white, size: 20),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatCardTime(String start, String end) {
    return '$start\n-\n$end';
  }
}