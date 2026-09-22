import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:student_companion/services/material_service.dart';
import 'package:student_companion/widgets/app_refresh_wrapper.dart';
import 'package:student_companion/screens/profile_settings_screen.dart';
import 'package:student_companion/screens/course_registration_screen.dart';
import 'package:student_companion/services/registration_service.dart';
import 'package:student_companion/services/class_service.dart';
import 'package:student_companion/models/timetable_models.dart';

class PlaceholderScreen extends StatelessWidget {
  final String title;
  const PlaceholderScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFC62828),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Center(
        child: Text(
          '$title Feature Module coming soon!',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  final String? studentDepartment;
  final int? studentLevel;
  final VoidCallback? onNavigateToMyClasses; // <-- NEW: Tab navigation trigger
  final MaterialService? materialService;

  const DashboardScreen({
    super.key,
    this.materialService,
    this.studentDepartment,
    this.studentLevel,
    this.onNavigateToMyClasses,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final ClassService _classService = ClassService();
  Future<DashboardTimetablePackage>? _timetableFuture;

  Map<String, dynamic>? _studentData;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadInitialActivePageData();
  }

  Future<void> _loadInitialActivePageData() async {
    await _refreshActivePageData();
  }

  Future<void> _refreshActivePageData() async {
    try {
      final User? user = _auth.currentUser;
      if (user != null) {
        await user.reload();

        String? freshGooglePhotoUrl;
        for (var profile in user.providerData) {
          if (profile.providerId == 'google.com' && profile.photoURL != null) {
            freshGooglePhotoUrl = profile.photoURL;
            break;
          }
        }
        if (freshGooglePhotoUrl != null &&
            freshGooglePhotoUrl != user.photoURL) {
          await user.updatePhotoURL(freshGooglePhotoUrl);
        }

        DocumentSnapshot doc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get();

        if (mounted && doc.exists) {
          setState(() {
            _studentData = doc.data() as Map<String, dynamic>?;

            final String dept =
                _studentData?['department'] ?? 'Computer Science';
            final int lvl =
                int.tryParse(_studentData?['level']?.toString() ?? '') ?? 100;

            _timetableFuture = _fetchAndCompileTimetable(dept, lvl);
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error updating localized page information: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<DashboardTimetablePackage> _fetchAndCompileTimetable(
    String dept,
    int lvl,
  ) async {
    final Map<String, dynamic> rawResult = await _classService
        .fetchValidatedTimetableData(
          studentDepartment: dept,
          studentLevel: lvl,
        );

    if (rawResult['isOfflineWarningRequired'] == true && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Viewing local copy that might be outdated as we could not reach the servers.',
            ),
            backgroundColor: Color(0xFFC62828),
            duration: Duration(seconds: 4),
          ),
        );
      });
    }

    return await _classService.compileDashboardPackage(
      rawTimetableCourses: rawResult['courses'] ?? [],
      session: rawResult['session'] ?? '2026.2027',
      semester: rawResult['semester'] ?? 'First',
    );
  }

  void _navigateToModule(String moduleName) {
    final User? user = _auth.currentUser;

    if (moduleName == 'Course Registration' && user != null) {
      final String department =
          _studentData?['department'] ?? 'Computer Science';
      final String uid = user.uid;

      final dynamic rawEntryYear = _studentData?['entryYear'] ?? 2026;
      final int entryYearAsInt = rawEntryYear is int
          ? rawEntryYear
          : (int.tryParse(rawEntryYear.toString()) ?? 2026);

      final String currentActiveSession = "2025.2026";

      final RegistrationService service = RegistrationService();
      final int automatedLevel = service.calculateCurrentLevel(
        entryYear: entryYearAsInt,
        currentSession: currentActiveSession,
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CourseRegistrationScreen(
            studentDepartment: department,
            studentUid: uid,
            studentLevel: automatedLevel,
          ),
        ),
      ).then((_) => _refreshActivePageData());
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PlaceholderScreen(title: moduleName),
      ),
    );
  }

  bool _checkForClashingClasses(List<ScheduledClassModel> classes) {
    if (classes.length < 2) return false;
    final Set<String> uniqueStartTimes = {};
    for (var item in classes) {
      if (uniqueStartTimes.contains(item.startTime)) {
        return true;
      }
      uniqueStartTimes.add(item.startTime);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final User? user = _auth.currentUser;

    const Color brandPrimaryRed = Color(0xFFC62828);
    const Color brandTanBg = Color(0xFFF2EFE9);
    const Color brandPillOrange = Color.from(
      alpha: 1,
      red: 0.961,
      green: 0.69,
      blue: 0.439,
    );

    String displayName = user?.displayName ?? 'Student';
    String subTitleText = 'No Identity Set';

    if (_studentData != null) {
      displayName =
          _studentData!['fullName'] ?? _studentData!['name'] ?? displayName;
      final bool isJamb = _studentData!['identifierType'] == 'jamb';
      subTitleText = isJamb
          ? (_studentData!['jambNumber'] ?? 'JAMB Pending')
          : (_studentData!['matricNumber'] ?? 'No Matric Number');
    }

    final String formattedDate = DateFormat(
      'EEEE, MMM d',
    ).format(DateTime.now());
    final int hour = DateTime.now().hour;
    final String dynamicGreeting = hour < 12
        ? "Good Morning."
        : hour < 17
        ? "Good Afternoon."
        : "Good Evening.";

    return Scaffold(
      backgroundColor: brandTanBg,
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: brandPillOrange),
              )
            : Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    children: [
                      // ==========================================
                      // 1. RIGID TOP BAR
                      // ==========================================
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          24.0,
                          16.0,
                          24.0,
                          8.0,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onTap: () {
                                Navigator.of(context)
                                    .push(
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const ProfileSettingsScreen(),
                                      ),
                                    )
                                    .then((_) {
                                      _refreshActivePageData();
                                    });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: brandPillOrange.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: Colors.white30,
                                      child: ClipOval(
                                        child: user?.photoURL != null
                                            ? Image.network(
                                                "${user!.photoURL!}?t=${DateTime.now().millisecondsSinceEpoch}",
                                                width: 36,
                                                height: 36,
                                                fit: BoxFit.cover,
                                                errorBuilder:
                                                    (
                                                      context,
                                                      error,
                                                      stackTrace,
                                                    ) {
                                                      return const Icon(
                                                        Icons.person,
                                                        color: brandPrimaryRed,
                                                        size: 20,
                                                      );
                                                    },
                                              )
                                            : const Icon(
                                                Icons.person,
                                                color: brandPrimaryRed,
                                                size: 20,
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Hi, $displayName',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: Colors.black87,
                                          ),
                                        ),
                                        Text(
                                          subTitleText,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 12,
                                      color: Colors.black38,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.notifications_none_outlined,
                                size: 28,
                                color: Colors.black87,
                              ),
                              onPressed: () =>
                                  _navigateToModule('Notifications Feed'),
                            ),
                          ],
                        ),
                      ),

                      // ==========================================
                      // 2. SCROLLABLE CONTENT PANE
                      // ==========================================
                      Expanded(
                        child: AppRefreshWrapper(
                          onRefresh: _refreshActivePageData,
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24.0,
                                12.0,
                                24.0,
                                8.0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    formattedDate,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF9E7E5D),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    dynamicGreeting,
                                    style: const TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF9A6E43),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  FutureBuilder<DashboardTimetablePackage>(
                                    future: _timetableFuture,
                                    builder: (context, snapshot) {
                                      String bannerMessage =
                                          "Organizing your timeline tracks for the day...";
                                      if (snapshot.connectionState ==
                                              ConnectionState.done &&
                                          snapshot.hasData) {
                                        bannerMessage =
                                            snapshot.data!.subHeadlineText ??
                                            "Reviewing your academic calendar matrix.";
                                      }
                                      return Text(
                                        bannerMessage,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          color: Color(0xFF9A6E43),
                                          height: 1.3,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 20),

                                  // ==========================================
                                  // DYNAMIC UPCOMING CLASSES CONTAINER
                                  // ==========================================
                                  FutureBuilder<DashboardTimetablePackage>(
                                    future: _timetableFuture,
                                    builder: (context, snapshot) {
                                      if (snapshot.connectionState ==
                                          ConnectionState.waiting) {
                                        return _buildDashboardCard(
                                          title: 'Upcoming Classes',
                                          icon: Icons.calendar_today_rounded,
                                          child: const Center(
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                vertical: 24.0,
                                              ),
                                              child: CircularProgressIndicator(
                                                color: brandPrimaryRed,
                                              ),
                                            ),
                                          ),
                                        );
                                      }

                                      final package = snapshot.data;

                                      if (package == null ||
                                          package.remainingClasses.isEmpty) {
                                        return _buildDashboardCard(
                                          title:
                                              package?.headlineText ??
                                              'Upcoming Classes',
                                          icon: Icons.calendar_today_rounded,
                                          actionLabel: 'View Schedule',
                                          onActionTap: widget
                                              .onNavigateToMyClasses, // <-- NEW: Switches tab
                                          child: Center(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 24.0,
                                                  ),
                                              child: Text(
                                                package?.headlineText ??
                                                    "No registered classes mapped for today.",
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.black45,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }

                                      final bool listsHaveClashes =
                                          _checkForClashingClasses(
                                            package.remainingClasses,
                                          );
                                      final bool allLocationsKnown = package
                                          .remainingClasses
                                          .every(
                                            (c) => !c.venue.contains("TBD"),
                                          );
                                      final bool shouldShowCrowdsource =
                                          !allLocationsKnown;

                                      final double? structuralMaxHeight =
                                          package.remainingClasses.length > 3
                                          ? 315.0
                                          : null;
                                      Widget
                                      classesListTree = ListView.separated(
                                        shrinkWrap: structuralMaxHeight == null,
                                        physics: structuralMaxHeight == null
                                            ? const NeverScrollableScrollPhysics()
                                            : const BouncingScrollPhysics(),
                                        itemCount:
                                            package.remainingClasses.length,
                                        separatorBuilder: (context, index) =>
                                            const SizedBox(height: 12),
                                        itemBuilder: (context, index) {
                                          final ScheduledClassModel model =
                                              package.remainingClasses[index];
                                          final now = DateTime.now();

                                          // 1. HARD CALENDAR GUARD: Saturday (6) and Sunday (7) are strictly weekends
                                          final bool isWeekendDay =
                                              (now.weekday ==
                                                  DateTime.saturday ||
                                              now.weekday == DateTime.sunday);

                                          bool isCurrentlyActive = false;
                                          bool isLessThan15MinsAway = false;
                                          String countdownText = '';

                                          // 2. ONLY execute countdown math on actual school days (Monday - Friday)
                                          if (!isWeekendDay &&
                                              package.state !=
                                                  CurrentAcademicState
                                                      .weekendPreview) {
                                            try {
                                              final startParts = model.startTime
                                                  .split(':');
                                              final endParts = model.endTime
                                                  .split(':');

                                              if (startParts.length == 2 &&
                                                  endParts.length == 2) {
                                                final start = DateTime(
                                                  now.year,
                                                  now.month,
                                                  now.day,
                                                  int.parse(startParts[0]),
                                                  int.parse(startParts[1]),
                                                );
                                                final end = DateTime(
                                                  now.year,
                                                  now.month,
                                                  now.day,
                                                  int.parse(endParts[0]),
                                                  int.parse(endParts[1]),
                                                );

                                                if (now.isAfter(start) &&
                                                    now.isBefore(end)) {
                                                  isCurrentlyActive = true;
                                                  final remainingMins = end
                                                      .difference(now)
                                                      .inMinutes;
                                                  countdownText =
                                                      'Ends in $remainingMins ${remainingMins == 1 ? "min" : "mins"}';
                                                } else if (now.isBefore(
                                                  start,
                                                )) {
                                                  final startDiffMins = start
                                                      .difference(now)
                                                      .inMinutes;

                                                  if (startDiffMins > 0 &&
                                                      startDiffMins <= 60) {
                                                    countdownText =
                                                        'Starts in $startDiffMins ${startDiffMins == 1 ? "min" : "mins"}';
                                                  }

                                                  if (startDiffMins > 0 &&
                                                      startDiffMins < 15) {
                                                    isLessThan15MinsAway = true;
                                                  }
                                                }
                                              }
                                            } catch (_) {}
                                          }

                                          // Format clean time label (e.g. 09:00 AM)
                                          final parts = model.startTime.split(
                                            ':',
                                          );
                                          String cleanTimeLabel =
                                              model.startTime;
                                          if (parts.length == 2) {
                                            final int hr =
                                                int.tryParse(parts[0]) ?? 12;
                                            final String period = hr >= 12
                                                ? "\nPM"
                                                : "\nAM";
                                            final int displayHr = hr > 12
                                                ? hr - 12
                                                : hr == 0
                                                ? 12
                                                : hr;
                                            cleanTimeLabel =
                                                "$displayHr:${parts[1]}$period";
                                          }

                                          return _buildClassTile(
                                            title:
                                                "${model.courseCode}\n${model.courseTitle}",
                                            meta: model.venue,
                                            time: cleanTimeLabel,
                                            subtitle:
                                                countdownText, // <-- Guaranteed empty string '' on weekends!
                                            highlightTime: isCurrentlyActive,
                                            isAlertUrgent:
                                                isLessThan15MinsAway &&
                                                !isCurrentlyActive,
                                            isLocationMissing: model.venue
                                                .contains("TBD"),
                                          );
                                        },
                                      );

                                      return _buildDashboardCard(
                                        title: package.headlineText,
                                        icon: Icons.calendar_today_rounded,
                                        actionLabel: 'View Schedule',
                                        onActionTap: widget
                                            .onNavigateToMyClasses, // <-- NEW: Switches tab
                                        child: Column(
                                          children: [
                                            if (structuralMaxHeight != null)
                                              SizedBox(
                                                height: structuralMaxHeight,
                                                child: classesListTree,
                                              )
                                            else
                                              classesListTree,

                                            // ==========================================
                                            // CLEANED ACTION FOOTER BRANCHING
                                            // ==========================================
                                            if (listsHaveClashes) ...[
                                              const SizedBox(height: 16),
                                              SizedBox(
                                                height: 48,
                                                child: ListView(
                                                  scrollDirection:
                                                      Axis.horizontal,
                                                  physics:
                                                      const BouncingScrollPhysics(),
                                                  children: [
                                                    _buildHorizontalActionChip(
                                                      text:
                                                          'Schedule Conflict Detected',
                                                      color: brandPrimaryRed
                                                          .withValues(
                                                            alpha: 0.15,
                                                          ),
                                                      icon: Icons
                                                          .warning_amber_rounded,
                                                    ),
                                                    if (shouldShowCrowdsource) ...[
                                                      const SizedBox(width: 8),
                                                      _buildHorizontalActionChip(
                                                        text:
                                                            'Know locations? Update them.',
                                                        color: brandPillOrange
                                                            .withValues(
                                                              alpha: 0.8,
                                                            ),
                                                        icon: Icons.map,
                                                        onTap: () =>
                                                            _navigateToModule(
                                                              'Crowdsourced Wayfinding map',
                                                            ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ] else if (shouldShowCrowdsource) ...[
                                              const SizedBox(height: 16),
                                              InkWell(
                                                onTap: () => _navigateToModule(
                                                  'Crowdsourced Wayfinding map',
                                                ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 12,
                                                        horizontal: 16,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: brandPillOrange
                                                        .withValues(alpha: 0.7),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          16,
                                                        ),
                                                  ),
                                                  child: const Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    children: [
                                                      Text(
                                                        'Know a class location?\nHelp your coursemates locate it.',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          height: 1.3,
                                                        ),
                                                      ),
                                                      Icon(
                                                        Icons.arrow_forward_ios,
                                                        size: 14,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 20),

                                  _buildDashboardCard(
                                    title: 'Campus News',
                                    icon: Icons.supervised_user_circle_outlined,
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE5E8EF),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Column(
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'STUDENTS\' WEEK: A RECAP AND RISING EXPECTATIONS FOR 2026',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        fontSize: 13,
                                                        height: 1.3,
                                                      ),
                                                    ),
                                                    SizedBox(height: 16),
                                                    Text(
                                                      '25th March • Fatoriza Elizabeth',
                                                      style: TextStyle(
                                                        color: Colors.black54,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                child: Container(
                                                  width: 100,
                                                  height: 65,
                                                  color: Colors.black26,
                                                  child: const Icon(
                                                    Icons.image,
                                                    color: Colors.white54,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                width: 24,
                                                height: 5,
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFF6E4E2D,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              CircleAvatar(
                                                radius: 3,
                                                backgroundColor: brandPillOrange
                                                    .withValues(alpha: 0.5),
                                              ),
                                              const SizedBox(width: 4),
                                              CircleAvatar(
                                                radius: 3,
                                                backgroundColor: brandPillOrange
                                                    .withValues(alpha: 0.5),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Note: The self-contained 64px Bottom Navigation Bar
                      // container that was previously here has been removed,
                      // as MainShell now manages the root tab bar!
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildHorizontalActionChip({
    required String text,
    required Color color,
    required IconData icon,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Colors.black87),
            const SizedBox(width: 8),
            Text(
              text,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // UPGRADED: Now supports clickable header badges (like "View Schedule")
  Widget _buildDashboardCard({
    required String title,
    required IconData icon,
    required Widget child,
    String? actionLabel,
    VoidCallback? onActionTap,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF5D6B7),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
              if (actionLabel != null && onActionTap != null)
                InkWell(
                  onTap: onActionTap,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFC62828).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actionLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFC62828),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10,
                          color: Color(0xFFC62828),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Icon(icon, size: 24, color: Colors.black87),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildClassTile({
    required String title,
    required String meta,
    required String time,
    required String subtitle,
    bool highlightTime = false,
    bool isAlertUrgent = false,
    bool isLocationMissing = false,
  }) {
    final Color countdownTextColor = isAlertUrgent
        ? const Color(0xFFC62828)
        : Colors.black87;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E8EF),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2.0),
                      child: Icon(Icons.code, size: 16, color: Colors.black54),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          height: 1.2,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      isLocationMissing ? Icons.help : Icons.location_on,
                      size: 14,
                      color: isLocationMissing
                          ? const Color(0xFF9E7E5D)
                          : Colors.black54,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        meta,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                time,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: highlightTime
                      ? const Color(0xFFC62828)
                      : Colors.black87,
                  height: 1.1,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 10,
                    color: countdownTextColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
