import 'package:flutter/foundation.dart';

/// Represents a single configured study session window within the week.
@immutable
class StudyDay {
  /// Name of the weekday (e.g., 'Monday', 'Wednesday').
  final String dayName;

  /// Session start time in 24-hour HH:mm string format (e.g., "18:00").
  final String startTime;

  /// Session length strictly constrained to whitelisted duration values.
  final int durationMinutes;

  const StudyDay({
    required this.dayName,
    required this.startTime,
    required this.durationMinutes,
  });

  factory StudyDay.fromJson(Map<String, dynamic> json) {
    return StudyDay(
      dayName: json['dayName'] as String,
      startTime: json['startTime'] as String,
      durationMinutes: (json['durationMinutes'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'dayName': dayName,
        'startTime': startTime,
        'durationMinutes': durationMinutes,
      };

  StudyDay copyWith({
    String? dayName,
    String? startTime,
    int? durationMinutes,
  }) {
    return StudyDay(
      dayName: dayName ?? this.dayName,
      startTime: startTime ?? this.startTime,
      durationMinutes: durationMinutes ?? this.durationMinutes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudyDay &&
          runtimeType == other.runtimeType &&
          dayName.trim().toLowerCase() == other.dayName.trim().toLowerCase() &&
          startTime == other.startTime &&
          durationMinutes == other.durationMinutes;

  @override
  int get hashCode =>
      dayName.trim().toLowerCase().hashCode ^
      startTime.hashCode ^
      durationMinutes.hashCode;
}