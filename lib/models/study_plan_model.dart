import 'package:flutter/foundation.dart';
import 'study_session_model.dart';

/// Represents a generated weekly study plan scoped to a specific Monday-Sunday date range.
@immutable
class StudyPlanModel {
  final String weekStart;   // Format: YYYY-MM-DD (Monday)
  final String weekEnd;     // Format: YYYY-MM-DD (Sunday)
  final String expiresAt;   // ISO-8601 (Sunday 23:59:59)
  final String generatedAt; // ISO-8601 Timestamp
  final List<StudySessionModel> sessions;

  const StudyPlanModel({
    required this.weekStart,
    required this.weekEnd,
    required this.expiresAt,
    required this.generatedAt,
    required this.sessions,
  });

  /// Quick helper getter to check if the plan has expired
  bool get isExpired {
    final expiryDate = DateTime.tryParse(expiresAt);
    if (expiryDate == null) return true;
    return DateTime.now().isAfter(expiryDate);
  }

  /// Construct an empty plan for users with no registered courses.
  factory StudyPlanModel.empty({
    required String weekStart,
    required String weekEnd,
    required String expiresAt,
  }) {
    return StudyPlanModel(
      weekStart: weekStart,
      weekEnd: weekEnd,
      expiresAt: expiresAt,
      generatedAt: DateTime.now().toIso8601String(),
      sessions: const [],
    );
  }

  factory StudyPlanModel.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'] as List<dynamic>? ?? [];

    return StudyPlanModel(
      weekStart: json['weekStart'] as String,
      weekEnd: json['weekEnd'] as String,
      expiresAt: json['expiresAt'] as String,
      generatedAt: json['generatedAt'] as String,
      sessions: rawSessions
          .map((s) => StudySessionModel.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'weekStart': weekStart,
        'weekEnd': weekEnd,
        'expiresAt': expiresAt,
        'generatedAt': generatedAt,
        'sessions': sessions.map((s) => s.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudyPlanModel &&
          runtimeType == other.runtimeType &&
          weekStart == other.weekStart &&
          weekEnd == other.weekEnd &&
          listEquals(sessions, other.sessions);

  @override
  int get hashCode =>
      weekStart.hashCode ^ weekEnd.hashCode ^ Object.hashAll(sessions);
}