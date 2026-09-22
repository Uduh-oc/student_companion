import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/study_plan_model.dart';
import '../models/study_session_model.dart';
import 'study_settings_service.dart';

class StudyPlannerService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final StudySettingsService _settingsService;

  StudyPlannerService({
    required StudySettingsService settingsService,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _settingsService = settingsService,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  String get _currentUserId {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('User is not authenticated.');
    }
    return user.uid;
  }

  DocumentReference<Map<String, dynamic>> get _planDocRef {
    return _firestore
        .collection('users')
        .doc(_currentUserId)
        .collection('studyPlans')
        .doc('currentWeek');
  }

  DocumentReference<Map<String, dynamic>> get _settingsDocRef {
    return _firestore
        .collection('users')
        .doc(_currentUserId)
        .collection('studySettings')
        .doc('config');
  }

  // ---------------------------------------------------------------------------
  // PUBLIC SERVICE METHODS
  // ---------------------------------------------------------------------------

  Future<StudyPlanModel?> getCurrentWeekPlan() async {
    final now = DateTime.now();
    final currentWeekBounds = _calculateWeekBounds(now);
    final docSnapshot = await _planDocRef.get();

    if (docSnapshot.exists && docSnapshot.data() != null) {
      final existingPlan = StudyPlanModel.fromJson(docSnapshot.data()!);

      if (existingPlan.weekStart == currentWeekBounds.weekStart) {
        return existingPlan;
      }
    }

    return await generateWeeklyPlan();
  }

  Future<StudyPlanModel?> generateWeeklyPlan() async {
    // 1. Requirement: Study settings document must exist
    final settingsDoc = await _settingsDocRef.get();
    if (!settingsDoc.exists) {
      return null;
    }

    // 2. Obtain fully hydrated settings via StudySettingsService
    // (StudySettingsService fetches and extracts course codes via academicCalendar metadata)
    final settings = await _settingsService.getSettings();
    final registeredCourses = settings.difficultyRatings.keys.toList();

    final weekBounds = _calculateWeekBounds(DateTime.now());

    // 3. Handle empty state: zero registered courses
    if (registeredCourses.isEmpty) {
      final emptyPlan = StudyPlanModel.empty(
        weekStart: weekBounds.weekStart,
        weekEnd: weekBounds.weekEnd,
        expiresAt: weekBounds.expiresAt
      );
      await savePlan(emptyPlan);
      return emptyPlan;
    }

    // 4. Generate round-robin rotated sessions sorted by difficulty
    final sessions = _generateWeightedRotatedSessions(
      studyDays: settings.studyDays,
      difficultyRatings: settings.difficultyRatings,
      registeredCourses: registeredCourses,
      weekStart: weekBounds.weekStart,
    );

    final generatedPlan = StudyPlanModel(
      weekStart: weekBounds.weekStart,
      weekEnd: weekBounds.weekEnd,
      expiresAt: weekBounds.expiresAt,
      generatedAt: DateTime.now().toIso8601String(),
      sessions: sessions,
    );

    // 5. Persist generated plan
    await savePlan(generatedPlan);
    return generatedPlan;
  }

  Future<void> savePlan(StudyPlanModel plan) async {
    await _planDocRef.set(plan.toJson(), SetOptions(merge: true));
  }

  Future<void> deleteCurrentWeekPlan() async {
    await _planDocRef.delete();
  }

  Future<StudyPlanModel?> regeneratePlan() async {
    await deleteCurrentWeekPlan();
    return await generateWeeklyPlan();
  }

  // ---------------------------------------------------------------------------
  // PLANNING & WEIGHTING ALGORITHM
  // ---------------------------------------------------------------------------

  /// Generates sessions using weighted difficulty ratings, consecutive course avoidance,
  /// and weekly start-offset rotation.
  List<StudySessionModel> _generateWeightedRotatedSessions({
    required List studyDays,
    required Map<String, int> difficultyRatings,
    required List<String> registeredCourses,
    required String weekStart,
  }) {
    if (studyDays.isEmpty || registeredCourses.isEmpty) {
      return const [];
    }

    // 1. Sort base course list by difficulty descending (3 -> 2 -> 1)
    final sortedCourses = List<String>.from(registeredCourses)
      ..sort((a, b) {
        final diffA = difficultyRatings[a] ?? 2;
        final diffB = difficultyRatings[b] ?? 2;
        if (diffB != diffA) return diffB.compareTo(diffA);
        return a.compareTo(b);
      });

    // 2. Initialize working weight pool for the week based on ratings
    final currentWeights = <String, int>{};
    for (final course in sortedCourses) {
      currentWeights[course] = (difficultyRatings[course] ?? 2).clamp(1, 3);
    }

    // 3. Compute week-based offset to rotate starting pick across weeks
    final weekOffset = _calculateWeekOffset(weekStart, sortedCourses.length);

    final sessions = <StudySessionModel>[];
    String? lastAssignedCourse;

    for (int i = 0; i < studyDays.length; i++) {
      final day = studyDays[i];

      // If all weights hit 0 but study days remain, re-hydrate working weights
      if (currentWeights.values.every((w) => w <= 0)) {
        for (final course in sortedCourses) {
          currentWeights[course] = (difficultyRatings[course] ?? 2).clamp(1, 3);
        }
      }

      String? selectedCourse;
      int highestWeight = -1;

      // Search courses starting from weekly rotated offset
      for (int c = 0; c < sortedCourses.length; c++) {
        final searchIndex = (c + weekOffset) % sortedCourses.length;
        final candidate = sortedCourses[searchIndex];
        final candidateWeight = currentWeights[candidate] ?? 0;

        if (candidateWeight <= 0) continue;

        // Rule: Avoid assigning same course twice consecutively when alternatives exist
        final hasAlternative = sortedCourses.any(
          (code) => code != candidate && (currentWeights[code] ?? 0) > 0,
        );
        if (candidate == lastAssignedCourse && hasAlternative) {
          continue;
        }

        // Pick candidate with highest remaining weight
        if (candidateWeight > highestWeight) {
          highestWeight = candidateWeight;
          selectedCourse = candidate;
        }
      }

      // Fallback if consecutive rule blocked all candidate picks
      selectedCourse ??= sortedCourses.firstWhere(
        (c) => (currentWeights[c] ?? 0) > 0,
        orElse: () => sortedCourses.first,
      );

      // Deplete dynamic weight and store session
      currentWeights[selectedCourse] = (currentWeights[selectedCourse] ?? 1) - 1;
      lastAssignedCourse = selectedCourse;

      sessions.add(
        StudySessionModel(
          dayName: day.dayName,
          courseCode: selectedCourse,
          startTime: day.startTime,
          durationMinutes: day.durationMinutes,
        ),
      );
    }

    return sessions;
  }

  /// Calculates an integer week offset from epoch weeks so week 1, week 2, etc.
  /// automatically rotate the starting course index.
  int _calculateWeekOffset(String weekStart, int courseCount) {
    if (courseCount <= 0) return 0;
    final date = DateTime.tryParse(weekStart) ?? DateTime.now();
    final daysSinceEpoch = date.millisecondsSinceEpoch ~/ (1000 * 60 * 60 * 24);
    final weekIndex = daysSinceEpoch ~/ 7;
    return weekIndex % courseCount;
  }

  // ---------------------------------------------------------------------------
  // WEEK BOUNDARY CALCULATIONS
  // ---------------------------------------------------------------------------

  _WeekBounds _calculateWeekBounds(DateTime date) {
    final monday = date.subtract(Duration(days: date.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));

    // Expiry is exact end of Sunday (23:59:59)
    final sundayEnd = DateTime(
      sunday.year,
      sunday.month,
      sunday.day,
      23,
      59,
      59,
    );

    return _WeekBounds(
      weekStart: _formatDate(monday),
      weekEnd: _formatDate(sunday),
      expiresAt: sundayEnd.toIso8601String()
    );
  }

  String _formatDate(DateTime dt) {
    final year = dt.year.toString().padLeft(4, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

class _WeekBounds {
  final String weekStart;
  final String weekEnd;
  final String expiresAt;

  const _WeekBounds({
    required this.weekStart,
    required this.weekEnd,
    required this.expiresAt,
  });
}