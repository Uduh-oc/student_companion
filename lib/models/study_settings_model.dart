import 'package:flutter/foundation.dart';
import 'study_day.dart';

/// Strongly-typed configuration model holding all user study planner preferences.
@immutable
class StudySettingsModel {
  final List<StudyDay> studyDays;
  final Map<String, int> difficultyRatings;
  final bool notificationsEnabled;

  const StudySettingsModel({
    required this.studyDays,
    required this.difficultyRatings,
    required this.notificationsEnabled,
  });

  /// Generates default in-memory settings configuration baseline.
  factory StudySettingsModel.defaultSettings({
    List<String> registeredCourses = const [],
  }) {
    final defaultRatings = <String, int>{};
    for (final course in registeredCourses) {
      final code = course.trim().toUpperCase();
      if (code.isNotEmpty) {
        defaultRatings[code] = 2; // Default Medium difficulty
      }
    }

    return StudySettingsModel(
      studyDays: const [
        StudyDay(dayName: 'Monday', startTime: '18:00', durationMinutes: 45),
        StudyDay(dayName: 'Wednesday', startTime: '18:00', durationMinutes: 45),
        StudyDay(dayName: 'Friday', startTime: '18:00', durationMinutes: 45),
      ],
      difficultyRatings: defaultRatings,
      notificationsEnabled: true,
    );
  }

factory StudySettingsModel.fromJson(Map<String, dynamic> json) {
  final rawDaysMap = json['studyDays'] as Map<String, dynamic>? ?? {};
  final rawRatings = json['difficultyRatings'] as Map<String, dynamic>? ?? {};

  final daysList = rawDaysMap.entries.map((entry) {
    final dayData = Map<String, dynamic>.from(entry.value as Map);
    return StudyDay(
      dayName: entry.key,
      startTime: dayData['startTime'] as String,
      durationMinutes: (dayData['durationMinutes'] as num).toInt(),
    );
  }).toList();

  return StudySettingsModel(
    studyDays: daysList,
    difficultyRatings: rawRatings.map(
      (k, v) => MapEntry(k.trim().toUpperCase(), (v as num).toInt()),
    ),
    notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
  );
}

  Map<String, dynamic> toJson() => {
        'studyDays' : {
          for(final day in studyDays)
            day.dayName: {
              'startTime': day.startTime,
              'durationMinutes' : day.durationMinutes
            }
        },
        'difficultyRatings' : difficultyRatings,
        'notificationsEnabled' : notificationsEnabled
      };

  StudySettingsModel copyWith({
    List<StudyDay>? studyDays,
    Map<String, int>? difficultyRatings,
    bool? notificationsEnabled,
  }) {
    return StudySettingsModel(
      studyDays: studyDays ?? this.studyDays,
      difficultyRatings: difficultyRatings ?? this.difficultyRatings,
      notificationsEnabled:
          notificationsEnabled ?? this.notificationsEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudySettingsModel) return false;
    if (notificationsEnabled != other.notificationsEnabled) return false;
    if (studyDays.length != other.studyDays.length) return false;

    for (int i = 0; i < studyDays.length; i++) {
      if (studyDays[i] != other.studyDays[i]) return false;
    }

    if (difficultyRatings.length != other.difficultyRatings.length) return false;
    for (final entry in difficultyRatings.entries) {
      if (other.difficultyRatings[entry.key] != entry.value) return false;
    }

    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(studyDays),
        Object.hashAll(difficultyRatings.entries),
        notificationsEnabled,
      );
}