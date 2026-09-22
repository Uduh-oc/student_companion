import 'package:flutter/foundation.dart';
import '../../models/notification_model.dart';
import '../../models/timetable_models.dart';
import '../class_service.dart';

/// Service responsible for generating today's class reminder notifications.
class ClassNotificationGenerator {
  final ClassService _classService;

  ClassNotificationGenerator({
    ClassService? classService,
  }) : _classService = classService ?? ClassService();

  /// Generates notification models for today's remaining or upcoming classes.
  ///
  /// Requires [studentDepartment] and [studentLevel] to query the appropriate timetable.
  /// Does NOT write to Firestore; returns a list of [NotificationModel] objects.
  Future<List<NotificationModel>> generate({
    String studentDepartment = '',
    int studentLevel = 100,
  }) async {
    try {
      final now = DateTime.now();

      // Retrieve today's user-registered classes resolved by ClassService
      final List<ScheduledClassModel> todayClasses =
          await _classService.getTodayScheduledClasses(
        studentDepartment: studentDepartment,
        studentLevel: studentLevel,
      );

      if (todayClasses.isEmpty) {
        return [];
      }

      final List<NotificationModel> notifications = [];

      for (int i = 0; i < todayClasses.length; i++) {
        final ScheduledClassModel classModel = todayClasses[i];

        // Parse start and end times to today's DateTime instances
        final DateTime classStartTime = _parseTimeToToday(classModel.startTime);
        final DateTime classEndTime = _parseTimeToToday(classModel.endTime);

        // Rule: Ignore classes that have already ended
        if (now.isAfter(classEndTime)) {
          continue;
        }

        final String formattedStartTime = _formatToReadableTime(classModel.startTime);
        final String notificationId =
            'class_${classModel.courseCode.replaceAll(' ', '_').toLowerCase()}_${now.year}${now.month}${now.day}_$i';

        notifications.add(
          NotificationModel(
            notificationId: notificationId,
            title: '${classModel.courseCode} Class Today',
            message: 'Starts at $formattedStartTime',
            type: NotificationType.classReminder,
            generatedAt: now,
            expiryDate: classEndTime, // Expiry aligned with class end time
            scheduledTime: classStartTime.subtract(const Duration(minutes: 15)), // 🔔 Scheduled time for OS local alarm
            isRead: false,
          ),
        );
      }

      return notifications;
    } catch (e) {
      if (kDebugMode) {
        print('Error in ClassNotificationGenerator: $e');
      }
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // TIME FORMATTING HELPERS
  // ---------------------------------------------------------------------------

  /// Helper to convert "HH:mm" (24-hour) or 12-hour time string into today's [DateTime] object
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
      // Check 12-hour format "02:30 PM" or "9:00 AM"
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
      // Fallback split for basic "HH:mm"
      final parts = cleanTime.split(':');
      if (parts.length == 2) {
        hour = int.tryParse(parts[0]) ?? 0;
        minute = int.tryParse(parts[1]) ?? 0;
      } else {
        return now;
      }
    }

    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  /// Helper to convert "14:30" string to "2:30 PM" format
  String _formatToReadableTime(String timeStr) {
    try {
      final parts = timeStr.split(':');
      if (parts.length != 2) return timeStr;
      final int hr = int.tryParse(parts[0]) ?? 0;
      final String mins = parts[1];
      final String period = hr >= 12 ? 'PM' : 'AM';
      final int displayHr = hr > 12 ? hr - 12 : (hr == 0 ? 12 : hr);
      return '$displayHr:$mins $period';
    } catch (_) {
      return timeStr;
    }
  }
}