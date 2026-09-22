import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../../models/notification_model.dart';

/// Service responsible for parsing the user's weekly study plan
/// and generating today's study reminder notifications.
class StudyNotificationGenerator {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  StudyNotificationGenerator({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  /// Generates study reminder notifications for today's planned sessions.
  ///
  /// Reads `users/{uid}/studyPlans/currentWeek` from Firestore.
  /// Does NOT write to Firestore; returns a list of [NotificationModel] objects.
  Future<List<NotificationModel>> generate() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];

      final now = DateTime.now();
      final String todayDayName = _getWeekdayName(now.weekday);

      // 1. Read currentWeek study plan from Firestore
      final planDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('studyPlans')
          .doc('currentWeek')
          .get();

      if (!planDoc.exists || planDoc.data() == null) {
        return [];
      }

      final data = planDoc.data()!;
      final List<dynamic> rawSessions = data['sessions'] as List<dynamic>? ?? [];

      if (rawSessions.isEmpty) {
        return [];
      }

      final List<NotificationModel> notifications = [];

      // 2. Iterate through planned sessions
      for (int i = 0; i < rawSessions.length; i++) {
        final Map<String, dynamic> session =
            Map<String, dynamic>.from(rawSessions[i] as Map);

        final String sessionDayName =
            (session['dayName'] ?? session['day'] ?? '').toString().trim();

        // 3. Compare today's weekday against session.dayName
        if (sessionDayName.toLowerCase() != todayDayName.toLowerCase()) {
          continue; // Ignore sessions from other days
        }

        final String courseCode = (session['courseCode'] ??
                session['subject'] ??
                session['title'] ??
                'Study')
            .toString()
            .trim();

        final String startTimeRaw =
            (session['startTime'] ?? '00:00').toString().trim();

        final int durationMinutes = _parseDuration(session);

        // Parse timing to today's DateTime instances
        final DateTime sessionStartTime = _parseTimeToToday(startTimeRaw);
        final DateTime sessionEndTime =
            sessionStartTime.add(Duration(minutes: durationMinutes));

        // 4. Ignore sessions that have already ended today
        if (now.isAfter(sessionEndTime)) {
          continue;
        }

        final String formattedStartTime = _formatToReadableTime(startTimeRaw);
        final String formattedCourseCode = _formatCourseCode(courseCode);

        final String notificationId =
            'study_${formattedCourseCode.replaceAll(' ', '_').toLowerCase()}_${now.year}${now.month}${now.day}_$i';

        notifications.add(
          NotificationModel(
            notificationId: notificationId,
            title: 'Study Session Today',
            message:
                '$formattedCourseCode at $formattedStartTime for $durationMinutes minutes',
            type: NotificationType.studyReminder,
            generatedAt: now,
            expiryDate: sessionEndTime, // expiry = session start time + duration
            scheduledTime: sessionStartTime.subtract(const Duration(minutes: 15)), // 🔔 Scheduled time for OS local alarm
            isRead: false,
          ),
        );
      }

      return notifications;
    } catch (e) {
      if (kDebugMode) {
        print('Error in StudyNotificationGenerator: $e');
      }
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // PARSING & FORMATTING HELPERS
  // ---------------------------------------------------------------------------

  /// Helper to convert DateTime weekday index into full weekday name string
  String _getWeekdayName(int weekday) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday'
    ];
    return days[(weekday - 1) % 7];
  }

  /// Defensive duration field extraction supporting various key name formats
  int _parseDuration(Map<String, dynamic> session) {
    final rawDuration = session['durationMinutes'] ??
        session['duration'] ??
        session['durationInMinutes'] ??
        session['lengthMinutes'];

    if (rawDuration is int) return rawDuration;
    if (rawDuration is String) {
      final parsed = int.tryParse(RegExp(r'\d+').firstMatch(rawDuration)?.group(0) ?? '');
      if (parsed != null) return parsed;
    }
    return 45; // Default to 45 minutes if unspecified
  }

  /// Converts "18:00" or "6:00 PM" strings into today's [DateTime] instance
  DateTime _parseTimeToToday(String timeStr) {
    final now = DateTime.now();
    final cleanTime = timeStr.trim();

    if (cleanTime.isEmpty) return now;

    int? hour;
    int? minute;

    // Check 24-hour format "HH:mm"
    final match24 = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(cleanTime);
    if (match24 != null) {
      hour = int.tryParse(match24.group(1)!);
      minute = int.tryParse(match24.group(2)!);
    } else {
      // Check 12-hour format "02:30 PM" or "6:00 PM"
      final match12 = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
          .firstMatch(cleanTime);
      if (match12 != null) {
        hour = int.tryParse(match12.group(1)!);
        minute = int.tryParse(match12.group(2)!);
        final period = match12.group(3)!.toUpperCase();

        if (period == 'PM' && hour != null && hour < 12) hour += 12;
        if (period == 'AM' && hour == 12) hour = 0;
      }
    }

    if (hour == null || minute == null) {
      // Fallback 12-hour / 24-hour parsing logic
      final upperStr = cleanTime.toUpperCase();
      final isPM = upperStr.contains('PM');
      final isAM = upperStr.contains('AM');

      final digitsOnly = cleanTime.replaceAll(RegExp(r'[^\d:]'), '').trim();
      final parts = digitsOnly.split(':');
      if (parts.isEmpty) return now;

      hour = int.tryParse(parts[0]) ?? 0;
      minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

      if (isPM && hour < 12) hour += 12;
      if (isAM && hour == 12) hour = 0;
    }

    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  /// Formats raw time string to clean "6:00 PM" format
  String _formatToReadableTime(String timeStr) {
    try {
      final dt = _parseTimeToToday(timeStr);
      final int hr = dt.hour;
      final String mins = dt.minute.toString().padLeft(2, '0');
      final String period = hr >= 12 ? 'PM' : 'AM';
      final int displayHr = hr > 12 ? hr - 12 : (hr == 0 ? 12 : hr);
      return '$displayHr:$mins $period';
    } catch (_) {
      return timeStr;
    }
  }

  /// Formats course code to standard spacing (e.g. "CSC304" -> "CSC 304")
  String _formatCourseCode(String code) {
    final regex = RegExp(r'^([A-Z]{3})(\d+)');
    final match = regex.firstMatch(code.toUpperCase().trim());
    if (match != null) {
      return '${match.group(1)} ${match.group(2)}';
    }
    return code;
  }
}