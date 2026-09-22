import 'package:flutter/foundation.dart';

/// Represents a single scheduled course study session in a weekly plan.
@immutable
class StudySessionModel {
  final String dayName;
  final String courseCode;
  final String startTime;
  final int durationMinutes;

  const StudySessionModel({
    required this.dayName,
    required this.courseCode,
    required this.startTime,
    required this.durationMinutes,
  });

  factory StudySessionModel.fromJson(Map<String, dynamic> json) {
    return StudySessionModel(
      dayName: json['dayName'] as String,
      courseCode: json['courseCode'] as String,
      startTime: json['startTime'] as String,
      durationMinutes: (json['durationMinutes'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'dayName': dayName,
        'courseCode': courseCode,
        'startTime': startTime,
        'durationMinutes': durationMinutes,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudySessionModel &&
          runtimeType == other.runtimeType &&
          dayName == other.dayName &&
          courseCode == other.courseCode &&
          startTime == other.startTime &&
          durationMinutes == other.durationMinutes;

  @override
  int get hashCode =>
      dayName.hashCode ^
      courseCode.hashCode ^
      startTime.hashCode ^
      durationMinutes.hashCode;
}