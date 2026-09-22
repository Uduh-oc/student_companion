import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:student_companion/models/timetable_models.dart';

class ClassService {
  static const String _versionKey = 'timetable_version_key';
  static const String _sessionKey = 'timetable_session_key';
  static const String _semesterKey = 'timetable_semester_key';
  static const String _timetableCachePrefix = 'cached_day_';

  static const List<String> _academicDays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  ];

  // =========================================================================
  // TIME & FORMATTING HELPERS
  // =========================================================================

  DateTime _parseTimeStringToToday(String timeStr) {
    final now = DateTime.now();
    final parts = timeStr.split(':');
    if (parts.length != 2) return now;

    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = int.tryParse(parts[1]) ?? 0;

    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  bool _isCurrentlyActive(String startTimeStr, String endTimeStr) {
    final now = DateTime.now();
    final start = _parseTimeStringToToday(startTimeStr);
    final end = _parseTimeStringToToday(endTimeStr);

    return now.isAfter(start) && now.isBefore(end);
  }

  String _calculateCountdownText({
    required String startTimeStr,
    required String endTimeStr,
    required bool isActive,
    bool isToday = true,
  }) {

    if(!isToday) return '';

    final now = DateTime.now();
    
    if (isActive) {
      final end = _parseTimeStringToToday(endTimeStr);
      final remainingMins = end.difference(now).inMinutes;
      return 'Ends in $remainingMins ${remainingMins == 1 ? "min" : "mins"}';
    } else {
      final start = _parseTimeStringToToday(startTimeStr);
      final startsInMins = start.difference(now).inMinutes;

      // Only show countdown if the class is 60 minutes or less away
      if (startsInMins <= 60 && startsInMins > 0) {
        return 'Starts in $startsInMins ${startsInMins == 1 ? "min" : "mins"}';
      } else {
        return '';
      }
    }
  }

  String _formatToReadableTime(String timeStr) {
    try {
      final parts = timeStr.split(':');
      if (parts.length != 2) return timeStr;
      final int hr = int.tryParse(parts[0]) ?? 0;
      final String mins = parts[1];
      final String period = hr >= 12 ? "PM" : "AM";
      final int displayHr = hr > 12 ? hr - 12 : hr == 0 ? 12 : hr;
      return "$displayHr:$mins $period";
    } catch (_) {
      return timeStr;
    }
  }

  String _getFirestoreDayName(int weekdayIndex) {
    switch (weekdayIndex) {
      case DateTime.monday: return 'Monday';
      case DateTime.tuesday: return 'Tuesday';
      case DateTime.wednesday: return 'Wednesday';
      case DateTime.thursday: return 'Thursday';
      case DateTime.friday: return 'Friday';
      case DateTime.saturday: return 'Monday'; 
      case DateTime.sunday: return 'Monday';   
      default: return 'Monday';
    }
  }

  String _formatCourseCode(String code) {
    final regex = RegExp(r'^([A-Z]{3})(\d+)');
    final match = regex.firstMatch(code.toUpperCase().trim());
    if (match != null) {
      return '${match.group(1)} ${match.group(2)}';
    }
    return code;
  }

  String _getWeekdayName(int weekday) {
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return names[weekday - 1];
  }

  String _getMonthName(int month) {
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    return months[month - 1];
  }

  // =========================================================================
  // CACHE MANAGEMENT
  // =========================================================================

  Future<void> _writeTimetableToLocalCache(String dayName, List<dynamic> coursesArray, int version, String session, String semester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_versionKey, version);
    await prefs.setString(_sessionKey, session);
    await prefs.setString(_semesterKey, semester);
    
    final jsonString = jsonEncode(coursesArray);
    await prefs.setString('$_timetableCachePrefix$dayName', jsonString);
  }

  Future<List<dynamic>?> _readTimetableFromLocalCache(String dayName) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('$_timetableCachePrefix$dayName');
    if (jsonString == null) return null;
    
    return jsonDecode(jsonString) as List<dynamic>;
  }

  Future<void> _clearEntireLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    
    await prefs.remove(_versionKey);
    await prefs.remove(_sessionKey);
    await prefs.remove(_semesterKey);
    
    for (String key in keys) {
      if (key.startsWith(_timetableCachePrefix)) {
        await prefs.remove(key);
      }
    }
  }

  // =========================================================================
  // FIRESTORE TIMETABLE DATA FETCHING
  // =========================================================================

  Future<Map<String, dynamic>> fetchValidatedTimetableData({
    required String studentDepartment,
    required int studentLevel,
    String? targetDay,
  }) async {
    final now = DateTime.now();
    final String currentDay = targetDay ?? _getFirestoreDayName(now.weekday);

    try {
      final calendarDoc = await FirebaseFirestore.instance
          .collection('academicCalendar')
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 30));

      if (calendarDoc.docs.isEmpty) throw Exception("Calendar unestablished");
      
      final metadataDoc = await FirebaseFirestore.instance
            .collection('academicCalendar')
            .doc('metadata')
            .get();
      
      final String activeSession = metadataDoc['activeSession']; 
      final String activeSemester = metadataDoc['activeSemester'];

      final timetableMetaDoc = await FirebaseFirestore.instance
          .collection('timetable')
          .doc(activeSession)
          .collection('semesters')
          .doc(activeSemester)
          .get()
          .timeout(const Duration(seconds: 30));

      final int serverVersion = timetableMetaDoc.data()?['versionNumber'] ?? 0;

      final prefs = await SharedPreferences.getInstance();
      final int localVersion = prefs.getInt(_versionKey) ?? -1;
      final String localSession = prefs.getString(_sessionKey) ?? '';
      final String localSemester = prefs.getString(_semesterKey) ?? '';

      if (activeSession != localSession || activeSemester != localSemester) {
        await _clearEntireLocalCache();
      } else if (serverVersion == localVersion) {
        final localCourses = await _readTimetableFromLocalCache(currentDay);
        if (localCourses != null) {
          return {
            'courses': localCourses,
            'isFromCache': true,
            'session': activeSession,
            'semester': activeSemester,
          };
        }
      }

      final dayDoc = await FirebaseFirestore.instance
          .collection('timetable')
          .doc(activeSession)
          .collection('semesters')
          .doc(activeSemester)
          .collection('days')
          .doc(currentDay)
          .get()
          .timeout(const Duration(seconds: 30));

      final List<dynamic> rawServerCoursesArray = dayDoc.data()?['courses'] ?? [];
      List<dynamic> unifiedCoursesArray = [];

      for (var entry in rawServerCoursesArray) {
        final Map<String, dynamic> timetableMap = Map<String, dynamic>.from(entry);
        final String code = (timetableMap['courseCode'] ?? '').toString().trim();
        
        String resolvedTitle = 'Untitled Course';
        int resolvedUnits = 0;

        if (code.isNotEmpty) {
          try {
            final catalogDoc = await FirebaseFirestore.instance
                .collection('courses')
                .doc(code)
                .get()
                .timeout(const Duration(seconds: 5));
            if (catalogDoc.exists) {
              resolvedTitle = catalogDoc.data()?['courseTitle'] ?? catalogDoc.data()?['title'] ?? 'Untitled Course';
              resolvedUnits = catalogDoc.data()?['units'] ?? 0;
            }
          } catch (_) {}
        }

        timetableMap['courseTitle'] = resolvedTitle;
        timetableMap['units'] = resolvedUnits;
        unifiedCoursesArray.add(timetableMap);
      }

      await _writeTimetableToLocalCache(currentDay, unifiedCoursesArray, serverVersion, activeSession, activeSemester);

      return {
        'courses': unifiedCoursesArray,
        'isFromCache': false,
        'session': activeSession,
        'semester': activeSemester,
      };

    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final localSessionFallback = prefs.getString(_sessionKey) ?? '2026.2027'; 
      final localSemesterFallback = prefs.getString(_semesterKey) ?? 'First';
      final localCoursesFallback = await _readTimetableFromLocalCache(currentDay);
      
      if (localCoursesFallback != null) {
        return {
          'courses': localCoursesFallback,
          'isFromCache': true,
          'session': localSessionFallback,
          'semester': localSemesterFallback,
          'isOfflineWarningRequired': true,
        };
      }
      
      return {
        'courses': [],
        'isFromCache': false,
        'session': 'Unknown',
        'semester': 'Unknown',
        'isCryptoBrickError': true,
      };
    }
  }

  // =========================================================================
  // DASHBOARD PACKAGE COMPILER
  // =========================================================================

  Future<DashboardTimetablePackage> compileDashboardPackage({
  required List<dynamic> rawTimetableCourses,
  required String session,
  required String semester,
}) async {
  final now = DateTime.now();
  final int currentWeekday = now.weekday;
  final bool isWeekend = (currentWeekday == DateTime.saturday || currentWeekday == DateTime.sunday);
  final String currentDayName = _getFirestoreDayName(currentWeekday);

  String headline = isWeekend ? "Monday's Schedule (Preview)" : "$currentDayName's Schedule";
  CurrentAcademicState calculatedState = isWeekend ? CurrentAcademicState.weekendPreview : CurrentAcademicState.noClassesToday;

  final String registrationDocId = "${session.replaceAll('/', '.')}_$semester";
  final String currentStudentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  List<String> registeredCourseCodes = [];
  bool registrationRecordExists = false;
  
  try {
    final regDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentStudentUid)
        .collection('registeredCourses')
        .doc(registrationDocId)
        .get();

    if (regDoc.exists) {
      registrationRecordExists = true;
      final List<dynamic> savedCourses = regDoc.data()?['courses'] ?? [];
      registeredCourseCodes = savedCourses
          .map((c) => (c['courseCode'] as String).trim().toUpperCase())
          .toList();
    }
  } catch (_) {}

  if (!registrationRecordExists || registeredCourseCodes.isEmpty) {
    return DashboardTimetablePackage(
      state: CurrentAcademicState.noClassesToday,
      headlineText: "You haven't registered courses",
      subHeadlineText: "",
      remainingClasses: [],
      completedClasses: [],
      totalScheduleForDay: [],
      classesCount: 0,
    );
  }

  if (rawTimetableCourses.isEmpty) {
    return DashboardTimetablePackage(
      state: calculatedState,
      headlineText: !isWeekend ? "No classes today." : headline,
      subHeadlineText: "Take this time to review your notes or dive into a hobby project.",
      remainingClasses: [],
      completedClasses: [],
      totalScheduleForDay: [],
      classesCount: 0,
    );
  }

  List<ScheduledClassModel> studentFilteredSchedule = [];

  for (var entry in rawTimetableCourses) {
    final Map<String, dynamic> timetableMap = entry as Map<String, dynamic>;
    final String rawCode = (timetableMap['courseCode'] ?? '').toString().trim();

    if (registeredCourseCodes.contains(rawCode.toUpperCase())) {
      final String readableCode = _formatCourseCode(rawCode);
      
      studentFilteredSchedule.add(
        ScheduledClassModel(
          courseCode: readableCode,
          courseTitle: timetableMap['courseTitle'] ?? 'Untitled Course',
          units: timetableMap['units'] ?? 0,
          startTime: timetableMap['startTime'] ?? '00:00',
          endTime: timetableMap['endTime'] ?? '00:00',
          venue: (timetableMap['venue'] == null || timetableMap['venue'].toString().trim().isEmpty) 
              ? "TBD (No Venue Assigned)" 
              : timetableMap['venue'],
        ),
      );
    }
  }

  studentFilteredSchedule.sort((a, b) => a.startTime.compareTo(b.startTime));
  final int totalClassCount = studentFilteredSchedule.length;

  if (totalClassCount == 0) {
    return DashboardTimetablePackage(
      state: isWeekend ? CurrentAcademicState.weekendPreview : CurrentAcademicState.noClassesToday,
      headlineText: isWeekend ? headline : "No registered classes today.",
      subHeadlineText: "Your schedule is clear today. Great time to catch up on personal coding projects!",
      remainingClasses: [],
      completedClasses: [],
      totalScheduleForDay: [],
      classesCount: 0,
    );
  }

  List<ScheduledClassModel> completed = [];
  List<ScheduledClassModel> remaining = [];
  ScheduledClassModel? currentActiveMatch;
  ScheduledClassModel? nextUpMatch;
  String? computedCountdown;

  // =========================================================================
  // WEEKEND PREVIEW vs. ACTIVE WEEKDAY LOGIC
  // =========================================================================
  if (isWeekend) {
    remaining = List.from(studentFilteredSchedule);
    
    // Pass Monday's first class so the UI preview card has data to display,
    // but DO NOT calculate countdowns or active states for it.
    if (studentFilteredSchedule.isNotEmpty) {
      nextUpMatch = studentFilteredSchedule.first;
    }
    
    currentActiveMatch = null;
    computedCountdown = null; // Strictly null on weekends
  } else {
    calculatedState = CurrentAcademicState.finishedForToday;
    headline = "You're done for today.";

    for (var model in studentFilteredSchedule) {
      final DateTime classEndTime = _parseTimeStringToToday(model.endTime);

      if (now.isAfter(classEndTime)) {
        completed.add(model);
      } else {
        remaining.add(model);
        if (_isCurrentlyActive(model.startTime, model.endTime)) {
          currentActiveMatch = model;
          calculatedState = CurrentAcademicState.classesActive;
          headline = "Currently in Class";
        }
      }
    }

    if (remaining.isNotEmpty) {
      if (currentActiveMatch != null) {
        if (remaining.length > 1) {
          nextUpMatch = remaining[1];
        }
      } else {
        nextUpMatch = remaining.first;
        calculatedState = CurrentAcademicState.classesActive;
        headline = "Next Class Upcoming";
      }
    }

    // Only compute live countdowns on actual weekdays
    if (currentActiveMatch != null) {
      computedCountdown = _calculateCountdownText(
        startTimeStr: currentActiveMatch.startTime,
        endTimeStr: currentActiveMatch.endTime,
        isActive: true,
        isToday: !isWeekend,
      );
    } else if (nextUpMatch != null) {
      computedCountdown = _calculateCountdownText(
        startTimeStr: nextUpMatch.startTime,
        endTimeStr: nextUpMatch.endTime,
        isActive: false,
        isToday: isWeekend,
      );
    }
  }

  // =========================================================================
  // SUB-HEADLINE TEXT RESOLUTION
  // =========================================================================
  String? dynamicSubHeadline;

  if (isWeekend) {
    dynamicSubHeadline = "Get a head start on your upcoming academic week.";
  } else if (calculatedState == CurrentAcademicState.finishedForToday) {
    dynamicSubHeadline = "All classes wrapped up! Time to hit the court or dive back into your Blender compositions.";
  } else if (remaining.isNotEmpty) {
    final int remainingCount = remaining.length;
    
    if (currentActiveMatch != null) {
      if (remainingCount > 1) {
        final ScheduledClassModel nextUp = remaining[1];
        final DateTime nextStart = _parseTimeStringToToday(nextUp.startTime);
        final int diffMins = nextStart.difference(now).inMinutes;

        if (diffMins <= 60 && diffMins > 0) {
          dynamicSubHeadline = "You're in class now. Next class starts in $diffMins ${diffMins == 1 ? 'minute' : 'minutes'}.";
        } else {
          dynamicSubHeadline = "You're in class now. Next class starts at ${_formatToReadableTime(nextUp.startTime)}.";
        }
      } else {
        dynamicSubHeadline = "You are currently in your final class of the day.";
      }   
    } else {
      final ScheduledClassModel nextUp = remaining.first;
      final DateTime targetStart = _parseTimeStringToToday(nextUp.startTime);
      final int differenceInMinutes = targetStart.difference(now).inMinutes;

      String timeIndicatorString = "";
      if (differenceInMinutes <= 60 && differenceInMinutes > 0) {
        timeIndicatorString = "starts in $differenceInMinutes ${differenceInMinutes == 1 ? "minute" : "minutes"}";
      } else {
        timeIndicatorString = "starts at ${_formatToReadableTime(nextUp.startTime)}";
      }

      if (totalClassCount == 1) {
        dynamicSubHeadline = "You have 1 class today, which $timeIndicatorString.";
      } else if (completed.isEmpty) {
        final String classWord = totalClassCount == 1 ? "class" : "classes";
        dynamicSubHeadline = "You have $totalClassCount $classWord today - first one $timeIndicatorString.";
      } else {
        final String remainingWord = remainingCount == 1 ? "class" : "classes";
        dynamicSubHeadline = "You have $remainingCount $remainingWord today - next one $timeIndicatorString.";
      }
    }
  }

  return DashboardTimetablePackage(
    state: calculatedState,
    headlineText: headline,
    subHeadlineText: dynamicSubHeadline,
    currentClass: currentActiveMatch,
    nextClass: nextUpMatch,
    remainingClasses: remaining,
    completedClasses: completed,
    totalScheduleForDay: studentFilteredSchedule,
    classesCount: totalClassCount,
    countdownText: computedCountdown,
  );
}
  // =========================================================================
  // MY CLASSES SCREEN HELPERS & NAVIGATION
  // =========================================================================

  /// Steps forward or backward through academic days (Mon-Fri) infinitely.
  String getAdjacentAcademicDay(String currentDay, {required bool next}) {
    int index = _academicDays.indexOf(currentDay);
    if (index == -1) index = 0;

    if (next) {
      return _academicDays[(index + 1) % _academicDays.length];
    } else {
      return _academicDays[(index - 1 + _academicDays.length) % _academicDays.length];
    }
  }

  /// Determines the preview section header title based on today's calendar day and target preview day.
  String getPreviewHeaderTitle(String targetPreviewDay) {
    final now = DateTime.now();
    final int todayWeekday = now.weekday;

    if (todayWeekday >= DateTime.friday && targetPreviewDay == 'Monday') {
      return "Monday's Schedule";
    }

    if (todayWeekday < DateTime.friday) {
      final calendarTomorrowName = _academicDays[todayWeekday];
      if (targetPreviewDay == calendarTomorrowName) {
        return "Tomorrow's Schedule";
      }
    }

    if (todayWeekday > DateTime.monday && todayWeekday <= DateTime.friday) {
      final calendarYesterdayName = _academicDays[todayWeekday - 2];
      if (targetPreviewDay == calendarYesterdayName) {
        return "Yesterday's Schedule";
      }
    }

    return "$targetPreviewDay's Schedule";
  }

  /// Determines the initial preview day when opening the My Classes screen.
  String getDefaultPreviewDay() {
    final now = DateTime.now();
    final int todayWeekday = now.weekday;

    if (todayWeekday >= DateTime.friday) {
      return 'Monday';
    }

    return _academicDays[todayWeekday];
  }

  /// Internal Helper: Fetches and cross-references user's registered classes for a given day name
  Future<List<ScheduledClassModel>> _getClassesForDay({
    required String dayName,
    required String studentDepartment,
    required int studentLevel,
  }) async {
    try {
      final Map<String, dynamic> rawResult = await fetchValidatedTimetableData(
        studentDepartment: studentDepartment,
        studentLevel: studentLevel,
        targetDay: dayName,
      );

      final List<dynamic> rawCourses = rawResult['courses'] ?? [];
      final String session = rawResult['session'] ?? '2026.2027';
      final String semester = rawResult['semester'] ?? 'First';

      if (rawCourses.isEmpty) return [];

      final String registrationDocId = "${session.replaceAll('/', '.')}_$semester";
      final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      
      List<String> registeredCourseCodes = [];
      if (uid.isNotEmpty) {
        try {
          final regDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .collection('registeredCourses')
              .doc(registrationDocId)
              .get();

          if (regDoc.exists) {
            final List<dynamic> saved = regDoc.data()?['courses'] ?? [];
            registeredCourseCodes = saved
                .map((c) => (c['courseCode'] as String).trim().toUpperCase())
                .toList();
          }
        } catch (_) {}
      }

      if (registeredCourseCodes.isEmpty) return [];

      List<ScheduledClassModel> studentClasses = [];

      for (var entry in rawCourses) {
        final Map<String, dynamic> timetableMap = Map<String, dynamic>.from(entry);
        final String rawCode = (timetableMap['courseCode'] ?? '').toString().trim();

        if (registeredCourseCodes.contains(rawCode.toUpperCase())) {
          final String readableCode = _formatCourseCode(rawCode);
          final String rawVenue = timetableMap['venue']?.toString().trim() ?? '';

          studentClasses.add(
            ScheduledClassModel(
              courseCode: readableCode,
              courseTitle: timetableMap['courseTitle'] ?? 'Untitled Course',
              units: timetableMap['units'] ?? 0,
              startTime: timetableMap['startTime'] ?? '00:00',
              endTime: timetableMap['endTime'] ?? '00:00',
              venue: rawVenue.isEmpty ? "TBD (No Venue Assigned)" : rawVenue,
              state: ClassState.preview,
            ),
          );
        }
      }

      studentClasses.sort((a, b) => a.startTime.compareTo(b.startTime));

      return studentClasses;
    } catch (_) {
      return [];
    }
  }

  // =========================================================================
  // MY CLASSES PACKAGE COMPILER
  // =========================================================================

  Future<MyClassesPagePackage> compileMyClassesPackage({
    String? targetPreviewDay,
    required String studentDepartment,
    required int studentLevel,
  }) async {
    final now = DateTime.now();
    final bool isWeekend = now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
    final String currentDayName = _academicDays.length >= now.weekday 
        ? _academicDays[now.weekday - 1] 
        : 'Monday';

    final String previewDay = targetPreviewDay ?? getDefaultPreviewDay();
    final String previewHeader = getPreviewHeaderTitle(previewDay);

    // Fetch Today's Classes
    List<ScheduledClassModel> todayClasses = [];
    if (!isWeekend) {
      todayClasses = await _getClassesForDay(
        dayName: currentDayName,
        studentDepartment: studentDepartment,
        studentLevel: studentLevel,
      );
    }

    // Evaluate States & Progress for Today
    int completedCount = 0;
    ScheduledClassModel? activeMatch;
    ScheduledClassModel? nextUpMatch;
    
    List<ScheduledClassModel> processedTodayClasses = [];

    for (var classModel in todayClasses) {
      final start = _parseTimeStringToToday(classModel.startTime);
      final end = _parseTimeStringToToday(classModel.endTime);

      ClassState state;
      if (now.isAfter(end)) {
        state = ClassState.completed;
        completedCount++;
      } else if (now.isAfter(start) && now.isBefore(end)) {
        state = ClassState.current;
        activeMatch = classModel;
      } else {
        state = ClassState.upcoming;
        if (nextUpMatch == null && now.isBefore(start)) {
          nextUpMatch = classModel;
        }
      }

      processedTodayClasses.add(classModel.copyWith(state: state));
    }

    // Construct Top Summary
    final int totalToday = processedTodayClasses.length;
    final double progressFraction = totalToday == 0 ? 0.0 : (completedCount / totalToday);

    String statusText = "No remaining classes today";
    if (isWeekend) {
      statusText = "No classes scheduled today";
    } else if (activeMatch != null) {
      final end = _parseTimeStringToToday(activeMatch.endTime);
      final remainingMins = end.difference(now).inMinutes;
      statusText = "${activeMatch.courseCode} ends in $remainingMins ${remainingMins == 1 ? 'minute' : 'minutes'}";
    } else if (nextUpMatch != null) {
      final start = _parseTimeStringToToday(nextUpMatch.startTime);
      final diffMins = start.difference(now).inMinutes;
      if (diffMins <= 60 && diffMins > 0) {
        statusText = "${nextUpMatch.courseCode} in $diffMins ${diffMins == 1 ? 'minute' : 'minutes'}";
      } else {
        statusText = "${nextUpMatch.courseCode} starts at ${_formatToReadableTime(nextUpMatch.startTime)}";
      }
    }

    // Fetch Preview Classes
    final List<ScheduledClassModel> rawPreviewClasses = await _getClassesForDay(
      dayName: previewDay,
      studentDepartment: studentDepartment,
      studentLevel: studentLevel,
    );

    final List<ScheduledClassModel> previewClasses = rawPreviewClasses
        .map((c) => c.copyWith(state: ClassState.preview))
        .toList();

    final String formattedDate = "${_getWeekdayName(now.weekday)}, ${_getMonthName(now.month)} ${now.day}";

    return MyClassesPagePackage(
      formattedDate: formattedDate,
      totalClassesToday: totalToday,
      statusSummaryText: statusText,
      progressFraction: progressFraction,
      todayClasses: processedTodayClasses,
      previewHeaderTitle: previewHeader,
      selectedPreviewDayName: previewDay,
      previewClasses: previewClasses,
    );
  }

  // =========================================================================
  // PERIODIC TICKER STREAM FOR LIVE UPDATES
  // =========================================================================

  Stream<DateTime> get periodicTicker {
    return Stream<DateTime>.periodic(
      const Duration(seconds: 60),
      (_) => DateTime.now(),
    );
  }

  // bool _isSameCalendarDay(DateTime date1, DateTime date2){
  //   return date1.year == date2.year &&
  //          date1.month == date2.month &&
  //          date1.day == date2.day;
  // }

  /// Helper method for notification and background generators to get today's filtered schedule
  Future<List<ScheduledClassModel>> getTodayScheduledClasses({
    required String studentDepartment,
    required int studentLevel,
  }) async {
    final now = DateTime.now();
    if (now.weekday == DateTime.saturday || now.weekday == DateTime.sunday) {
      return [];
    }

    final currentDayName = _getFirestoreDayName(now.weekday);
    return await _getClassesForDay(
      dayName: currentDayName,
      studentDepartment: studentDepartment,
      studentLevel: studentLevel,
    );
  }
}