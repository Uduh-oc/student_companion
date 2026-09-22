import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../../models/notification_model.dart';

/// Service responsible for monitoring course registration deadlines
/// and generating warning notifications for unregistered students.
class RegistrationNotificationGenerator {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  RegistrationNotificationGenerator({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  /// Generates registration reminder notifications if the user has not registered
  /// courses and today falls on a milestone trigger (14, 7, 3, or 1 day(s) remaining).
  ///
  /// Reads `academicCalendar/metadata` and `users/{uid}/registeredCourses`.
  /// Does NOT write to Firestore; returns a list of [NotificationModel] objects.
  Future<List<NotificationModel>> generate() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return [];

      // 1. Read registrationClosingDate from academicCalendar/metadata
      final metaDoc = await _firestore
          .collection('academicCalendar')
          .doc('metadata')
          .get();

      if (!metaDoc.exists || metaDoc.data() == null) {
        return [];
      }

      final data = metaDoc.data()!;
      final dynamic closingDateRaw = data['registrationClosingDate'];
      if (closingDateRaw == null) return [];

      final DateTime closingDate = _parseClosingDate(closingDateRaw);
      final now = DateTime.now();

      // Exit if registration deadline has already passed
      if (now.isAfter(closingDate)) {
        return [];
      }

      // 2. Calculate remaining days (normalized to midnight to avoid time-of-day offsets)
      final DateTime todayMidnight = DateTime(now.year, now.month, now.day);
      final DateTime closingMidnight =
          DateTime(closingDate.year, closingDate.month, closingDate.day);
      final int daysRemaining = closingMidnight.difference(todayMidnight).inDays;

      // Milestone trigger check: 14, 7, 3, and 1 day remaining
      const thresholdDays = [14, 7, 3, 1];
      if (!thresholdDays.contains(daysRemaining)) {
        return [];
      }

      // 3. Check if user has registered courses
      final regSnapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('registeredCourses')
          .get();

      bool hasRegisteredCourses = false;

      for (final doc in regSnapshot.docs) {
        final docData = doc.data();
        final List<dynamic> courses = docData['courses'] as List<dynamic>? ?? [];
        if (courses.isNotEmpty) {
          hasRegisteredCourses = true;
          break;
        }
      }

      // If user has already registered courses, return nothing
      if (hasRegisteredCourses) {
        return [];
      }

      // 4. Build registration reminder notification model
      final String dayLabel =
          daysRemaining == 1 ? '1 day' : '$daysRemaining days';

      final String notificationId =
          'registration_warning_${now.year}${now.month}${now.day}_d$daysRemaining';

      final notification = NotificationModel(
        notificationId: notificationId,
        title: 'Course Registration Required',
        message:
            'You have not registered courses. Registration closes in $dayLabel.',
        type: NotificationType.registrationReminder,
        generatedAt: now,
        expiryDate: closingDate, // Set expiry to closing date
        isRead: false,
      );

      return [notification];
    } catch (e) {
      if (kDebugMode) {
        print('Error in RegistrationNotificationGenerator: $e');
      }
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // HELPER METHODS
  // ---------------------------------------------------------------------------

  /// Defensive helper to parse DateTime from Firestore Timestamp, String, or Milliseconds
  DateTime _parseClosingDate(dynamic raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    } else if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.now();
    } else if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw);
    }
    return DateTime.now();
  }
}