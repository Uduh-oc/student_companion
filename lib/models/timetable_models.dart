enum CurrentAcademicState {
  noClassesToday,      // Weekday with empty schedule
  finishedForToday,     // All registered classes for the day have passed
  classesActive,        // Currently in a class or waiting for the next one
  weekendPreview,       // Saturday/Sunday displaying Monday's preview
}

enum ClassState {
  completed,
  current,
  upcoming,
  preview,
}

class ScheduledClassModel {
  final String courseCode;
  final String courseTitle;
  final int units;
  final String startTime; // e.g., "08:00"
  final String endTime;   // e.g., "10:00"
  final String venue;
  final ClassState state;

  ScheduledClassModel({
    required this.courseCode,
    required this.courseTitle,
    required this.units,
    required this.startTime,
    required this.endTime,
    required this.venue,
    this.state = ClassState.preview,
  });

  String get duration {
    try{
      final startParts = startTime.split('');
      final endParts = endTime.split('');
      if(startParts.length != 2 || endParts.length != 2) return '';

      final startMins = int.parse(startParts[0]) * 60 + int.parse(startParts[1]);
      final endMins = int.parse(endParts[0]) * 60 + int.parse(endParts[1]);
      final diffMins = endMins - startMins;

      if(diffMins <= 0) return '';

      final hours = diffMins/60;
      final remainingMins = diffMins % 60;

      if(hours > 0 && remainingMins > 0) {
        return '$hours ${hours == 1 ? "hr" : "hrs"} $remainingMins mins';
      } else if (hours > 0) {
        return '$hours ${hours == 1? "hour" : "hours"}';
      }else {
        return '$diffMins mins';
      }
    } catch (_) {
      return '';
    }
  } 

  ScheduledClassModel copyWith({
    String? courseCode,
    String? courseTitle,
    int? units,
    String? startTime,
    String? endTime,
    String? venue,
    ClassState? state,
  }) {
    return ScheduledClassModel(
      courseCode: courseCode ?? this.courseCode,
      courseTitle: courseTitle ?? this.courseTitle,
      units: units ?? this.units,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      venue: venue ?? this.venue,
      state: state ?? this.state,
    ); 
  }

  /// Factory converter to combine Timetable JSON map and Master Course details
  factory ScheduledClassModel.fromMaps({
    required Map<String, dynamic> timetableData,
    required Map<String, dynamic> masterCourseData,
    ClassState state = ClassState.preview,
  }) {
    return ScheduledClassModel(
      courseCode: timetableData['courseCode'] ?? 'UNK',
      courseTitle: masterCourseData['title'] ?? 'Untitled Course',
      units: masterCourseData['units'] ?? 0,
      startTime: timetableData['startTime'] ?? '00:00',
      endTime: timetableData['endTime'] ?? '00:00',
      venue: timetableData['venue'] == "" ? "TBD (No Venue Assigned)" : timetableData['venue'],
      state: state,
    );
  }
}

class DashboardTimetablePackage {
  final CurrentAcademicState state;
  final String headlineText;             // e.g., "Monday's Schedule (Preview)" or "You're done for today."
  final String? subHeadlineText;
  final ScheduledClassModel? currentClass; // Null if no class is active right now
  final ScheduledClassModel? nextClass;    // Null if it was the last class of the day
  final List<ScheduledClassModel> remainingClasses;
  final List<ScheduledClassModel> completedClasses;
  final List<ScheduledClassModel> totalScheduleForDay;
  final int classesCount;
  final String? countdownText;           // e.g., "Starts in 15 mins" or "Ends in 40 mins"

  DashboardTimetablePackage({
    required this.state,
    required this.headlineText,
    this.subHeadlineText,
    this.currentClass,
    this.nextClass,
    required this.remainingClasses,
    required this.completedClasses,
    required this.totalScheduleForDay,
    required this.classesCount,
    this.countdownText,
  });
}

class MyClassesPagePackage {
  // Top Summary Data (Always represents Today)
  final String formattedDate;
  final int totalClassesToday;
  final String statusSummaryText; // e.g., "CSC306 in 45 minutes" or "No remaining classes today"
  final double progressFraction;  // completedCount / totalClassesToday

  // Section One: Today's Schedule
  final List<ScheduledClassModel> todayClasses;

  // Section Two: Academic Day Preview
  final String previewHeaderTitle;   // e.g., "Tomorrow's Schedule", "Monday's Schedule"
  final String selectedPreviewDayName; // e.g., "Monday"
  final List<ScheduledClassModel> previewClasses;

  MyClassesPagePackage({
    required this.formattedDate,
    required this.totalClassesToday,
    required this.statusSummaryText,
    required this.progressFraction,
    required this.todayClasses,
    required this.previewHeaderTitle,
    required this.selectedPreviewDayName,
    required this.previewClasses,
  });
}