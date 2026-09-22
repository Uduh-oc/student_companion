// lib/services/study_settings_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/study_settings_model.dart';

/// Container for validation outcome details.
class SettingsValidationResult {
  final bool isValid;
  final List<String> errors;

  const SettingsValidationResult({
    required this.isValid,
    this.errors = const [],
  });

  factory SettingsValidationResult.success() =>
      const SettingsValidationResult(isValid: true);

  factory SettingsValidationResult.failure(List<String> errors) =>
      SettingsValidationResult(isValid: false, errors: errors);
}

/// Central configuration layer managing user study planner settings in Firestore.
/// Path: users/{uid}/studySettings/config
class StudySettingsService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final Future<List<String>> Function()? _registeredCoursesProvider;

  static const Set<int> _allowedDurations = {30, 45, 60, 90, 120};

  StudySettingsService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    Future<List<String>> Function()? registeredCoursesProvider,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _registeredCoursesProvider = registeredCoursesProvider;

  DocumentReference<Map<String, dynamic>> get _settingsDocRef {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('User is not authenticated.');
    }
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('studySettings')
        .doc('config');
  }

  // ---------------------------------------------------------------------------
  // LOAD & HYDRATE
  // ---------------------------------------------------------------------------

  /// Loads study settings from Firestore or returns default settings in memory.
  /// Dynamically hydrates unrated registered courses to 2 (Medium) and filters
  /// out unregistered course ratings without persisting changes until save.
  Future<StudySettingsModel> getSettings({
    List<String>? registeredCourses,
  }) async {
    final courses = registeredCourses ??
        (await _registeredCoursesProvider?.call()) ??
        (await _fetchRegisteredCoursesFromFirestore());

    final docSnapshot = await _settingsDocRef.get();

    StudySettingsModel baseModel;
    if (docSnapshot.exists && docSnapshot.data() != null) {
      baseModel = StudySettingsModel.fromJson(docSnapshot.data()!);
    } else {
      baseModel = StudySettingsModel.defaultSettings(
        registeredCourses: courses,
      );
    }

    return _hydrateAndCleanRatings(baseModel, courses);
  }

  /// Builds a fresh default settings model in memory WITHOUT writing to Firestore.
  StudySettingsModel getDefaultSettings({
    List<String> registeredCourses = const [],
  }) {
    return StudySettingsModel.defaultSettings(
      registeredCourses: registeredCourses,
    );
  }

// ---------------------------------------------------------------------------
  // DYNAMIC FIRESTORE REGISTERED COURSES FETCH
  // ---------------------------------------------------------------------------

  /// Evaluates active session/semester metadata from `/academicCalendar/metadata`
  /// and fetches course codes from `/users/{uid}/registeredCourses/{activeSession}_{activeSemester}`.
  Future<List<String>> _fetchRegisteredCoursesFromFirestore() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];

      // 1. Fetch metadata for active session and semester
      final metadataDoc =
          await _firestore.collection('academicCalendar').doc('metadata').get();

      if (!metadataDoc.exists || metadataDoc.data() == null) {
        return [];
      }

      final metadata = metadataDoc.data()!;
      final activeSession = metadata['activeSession'] as String?;
      final activeSemester = metadata['activeSemester'] as String?;

      if (activeSession == null ||
          activeSemester == null ||
          activeSession.isEmpty ||
          activeSemester.isEmpty) {
        return [];
      }

      // 2. Build doc ID format (e.g. 2026.2027_First)
      final docId = '${activeSession}_$activeSemester';

      // 3. Query active registered courses document
      final registeredDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('registeredCourses')
          .doc(docId)
          .get();

      if (!registeredDoc.exists || registeredDoc.data() == null) {
        return [];
      }

      final data = registeredDoc.data()!;

      // 4. Check standard keys AND dynamic docId key (e.g. data['2026.2027_First'])
      dynamic rawCourses = data['courses'] ??
          data['courseCodes'] ??
          data['registeredCourses'] ??
          data[docId];

      // Fallback: If not found, look for any List or Map in the document root
      if (rawCourses == null) {
        for (final entry in data.entries) {
          if (entry.value is List || entry.value is Map) {
            rawCourses = entry.value;
            break;
          }
        }
      }

      final extractedCodes = <String>[];

      if (rawCourses is List) {
        for (final item in rawCourses) {
          final code = _extractCourseCode(item, docId);
          if (code.isNotEmpty) extractedCodes.add(code);
        }
      } else if (rawCourses is Map) {
        for (final entry in rawCourses.entries) {
          // Check map value first, then map key
          final code = _extractCourseCode(entry.value, docId).isNotEmpty
              ? _extractCourseCode(entry.value, docId)
              : _extractCourseCode(entry.key, docId);
          if (code.isNotEmpty) extractedCodes.add(code);
        }
      }

      return extractedCodes;
    } catch (_) {
      return [];
    }
  }

  /// Extracts a valid course code (e.g., "CSC 306") from various string/map forms
  /// while rejecting document session keys (e.g., "2026.2027_First").
  String _extractCourseCode(dynamic item, String docId) {
    if (item is Map) {
      final code = (item['courseCode'] ??
              item['code'] ??
              item['course_code'] ??
              item['subjectCode'] ??
              '')
          .toString()
          .trim();
      return _extractCourseCode(code, docId);
    } else if (item is String) {
      final str = item.trim();

      // Reject session strings and doc IDs
      if (str.isEmpty ||
          str == docId ||
          RegExp(r'^\d{4}[\._\-]\d{4}', caseSensitive: false).hasMatch(str)) {
        return '';
      }

      // Format "CSC 306 - Database Systems" -> "CSC 306"
      final parts = str.split(RegExp(r'[\s\-:]+'));
      if (parts.length >= 2 &&
          RegExp(r'^[A-Za-z]{2,4}$').hasMatch(parts[0]) &&
          RegExp(r'^\d{3,4}$').hasMatch(parts[1])) {
        return '${parts[0].toUpperCase()} ${parts[1]}';
      }

      // Format direct code "CSC306" or "CSC 306"
      if (RegExp(r'^[A-Za-z]{2,4}\s?\d{3,4}', caseSensitive: false)
          .hasMatch(str)) {
        return str.toUpperCase();
      }
    }
    return '';
  }

  // ---------------------------------------------------------------------------
  // SAVE & VALIDATION
  // ---------------------------------------------------------------------------

  /// Validates and persists the working settings model to Firestore.
  Future<void> saveSettings(StudySettingsModel settings) async {
    final validation = validateSettings(settings);
    if (!validation.isValid) {
      throw FormatException(
        'Settings validation failed:\n- ${validation.errors.join('\n- ')}',
      );
    }

    await _settingsDocRef.set(settings.toJson(), SetOptions(merge: true));
  }

  // ---------------------------------------------------------------------------
  // VALIDATION ENGINE
  // ---------------------------------------------------------------------------

  /// Validates study days, time windows, and durations against domain rules.
  SettingsValidationResult validateSettings(StudySettingsModel settings) {
    final errors = <String>[];
    final seenDays = <String>{};

    for (final day in settings.studyDays) {
      final normalizedDay = _capitalize(day.dayName.trim());

      // 1. Unique day validation
      if (seenDays.contains(normalizedDay)) {
        errors.add('Duplicate study day detected for $normalizedDay.');
      }
      seenDays.add(normalizedDay);

      // 2. Duration whitelist validation
      if (!_allowedDurations.contains(day.durationMinutes)) {
        errors.add(
          'Invalid duration (${day.durationMinutes}m) for $normalizedDay. Allowed: 30, 45, 60, 90, 120.',
        );
      }

      // 3. 24hr Time format and window validation
      final timeMinutes = _parseToMinutes(day.startTime);
      if (timeMinutes == null) {
        errors.add(
          'Invalid time format "${day.startTime}" for $normalizedDay. Expected 24hr format HH:mm.',
        );
      } else {
        if (['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday']
            .contains(normalizedDay)) {
          // Weekday: 18:00 (6:00 PM) to 22:00 (10:00 PM)
          if (timeMinutes < 1080 || timeMinutes > 1320) {
            errors.add(
              'Weekday session ($normalizedDay) must start between 18:00 (6:00 PM) and 22:00 (10:00 PM).',
            );
          }
        } else if (normalizedDay == 'Saturday') {
          // Saturday: 10:00 (10:00 AM) to 15:00 (3:00 PM)
          if (timeMinutes < 600 || timeMinutes > 900) {
            errors.add(
              'Saturday session must start between 10:00 (10:00 AM) and 15:00 (3:00 PM).',
            );
          }
        } else if (normalizedDay == 'Sunday') {
          // Sunday: 16:00 (4:00 PM) to 22:00 (10:00 PM)
          if (timeMinutes < 960 || timeMinutes > 1320) {
            errors.add(
              'Sunday session must start between 16:00 (4:00 PM) and 22:00 (10:00 PM).',
            );
          }
        } else {
          errors.add('Unrecognized day of the week: ${day.dayName}.');
        }
      }
    }

    return errors.isEmpty
        ? SettingsValidationResult.success()
        : SettingsValidationResult.failure(errors);
  }

  // ---------------------------------------------------------------------------
  // COMPARISON & REGENERATION TRIGGERS
  // ---------------------------------------------------------------------------

  /// Checks if any settings values have changed between two instances.
  bool hasChanges(
    StudySettingsModel originalSettings,
    StudySettingsModel workingSettings,
  ) {
    return originalSettings != workingSettings;
  }

  /// Determines if changes require triggering StudyPlannerService timetable regeneration.
  bool requiresPlanRegeneration(
    StudySettingsModel originalSettings,
    StudySettingsModel workingSettings,
  ) {
    // 1. Study Day slots structural check
    if (originalSettings.studyDays.length != workingSettings.studyDays.length) {
      return true;
    }
    for (int i = 0; i < originalSettings.studyDays.length; i++) {
      if (originalSettings.studyDays[i] != workingSettings.studyDays[i]) {
        return true;
      }
    }

    // 2. Difficulty Ratings check
    if (originalSettings.difficultyRatings.length !=
        workingSettings.difficultyRatings.length) {
      return true;
    }
    for (final entry in originalSettings.difficultyRatings.entries) {
      if (workingSettings.difficultyRatings[entry.key] != entry.value) {
        return true;
      }
    }

    // Toggle changes to notifications do NOT trigger timetable regeneration
    return false;
  }

  // ---------------------------------------------------------------------------
  // PRIVATE HELPER METHODS
  // ---------------------------------------------------------------------------

  /// Performs dynamic hydration and cleanup on course ratings in memory.
  StudySettingsModel _hydrateAndCleanRatings(
    StudySettingsModel settings,
    List<String> registeredCourses,
  ) {
    final activeRegisteredCodes = registeredCourses
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet();

    final cleanedRatings = <String, int>{};

    // Keep stored ratings only for currently registered courses
    for (final entry in settings.difficultyRatings.entries) {
      final code = entry.key.trim().toUpperCase();
      if (activeRegisteredCodes.contains(code)) {
        cleanedRatings[code] = entry.value;
      }
    }

    // Dynamically hydrate newly registered courses with default 2 (Medium)
    for (final code in activeRegisteredCodes) {
      if (!cleanedRatings.containsKey(code)) {
        cleanedRatings[code] = 2;
      }
    }

    return settings.copyWith(difficultyRatings: cleanedRatings);
  }

  /// Converts "HH:mm" standard string into integer minutes past midnight.
  int? _parseToMinutes(String timeStr) {
    final parts = timeStr.trim().split(':');
    if (parts.length != 2) return null;

    final hours = int.tryParse(parts[0]);
    final minutes = int.tryParse(parts[1]);

    if (hours == null || minutes == null) return null;
    if (hours < 0 || hours > 23 || minutes < 0 || minutes > 59) return null;

    return (hours * 60) + minutes;
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1).toLowerCase();
  }
}