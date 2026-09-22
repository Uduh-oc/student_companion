import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/notification_model.dart';
import '../services/generators/class_notification_generators.dart';
import '../services/local_notification_service.dart';
import 'generators/study_notification_generator.dart';
import 'generators/registration_notification_generator.dart';

/// Exception wrapper for domain-level error handling across Notification operations
class NotificationException implements Exception {
  final String message;
  final dynamic originalError;

  NotificationException(this.message, [this.originalError]);

  @override
  String toString() => 'NotificationException: $message';
}

/// Orchestrator service responsible for daily notification regeneration,
/// expired notification cleanup, and Firestore persistence.
class NotificationService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final ClassNotificationGenerator _classGenerator;
  final StudyNotificationGenerator _studyGenerator;
  final RegistrationNotificationGenerator _registrationGenerator;

  NotificationService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    ClassNotificationGenerator? classGenerator,
    StudyNotificationGenerator? studyGenerator,
    RegistrationNotificationGenerator? registrationGenerator,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _classGenerator = classGenerator ?? ClassNotificationGenerator(),
        _studyGenerator = studyGenerator ?? StudyNotificationGenerator(),
        _registrationGenerator =
            registrationGenerator ?? RegistrationNotificationGenerator();

  // ---------------------------------------------------------------------------
  // AUTHENTICATION & PATH HELPERS
  // ---------------------------------------------------------------------------

  String get _currentUserId {
    final user = _auth.currentUser;
    if (user == null) {
      throw NotificationException('User is not authenticated.');
    }
    return user.uid;
  }

  /// Metadata document storing the last generation timestamp
  DocumentReference<Map<String, dynamic>> get _metaDocRef {
    return _firestore
        .collection('users')
        .doc(_currentUserId)
        .collection('notifications')
        .doc('metadata');
  }

  /// Subcollection reference mapper based on NotificationType
  CollectionReference<Map<String, dynamic>> _getSubcollectionRef(
    NotificationType type,
  ) {
    final String subcollectionName;
    switch (type) {
      case NotificationType.classReminder:
        subcollectionName = 'classNotifications';
        break;
      case NotificationType.studyReminder:
        subcollectionName = 'studyNotifications';
        break;
      case NotificationType.registrationReminder:
        subcollectionName = 'registrationNotifications';
        break;
    }

    return _firestore
        .collection('users')
        .doc(_currentUserId)
        .collection('notifications')
        .doc('data')
        .collection(subcollectionName);
  }

  /// Fetches the user's profile document to obtain department and level details
  Future<Map<String, dynamic>> _getUserProfileData() async {
    try {
      final docSnapshot = await _firestore.collection('users').doc(_currentUserId).get();
      if (docSnapshot.exists && docSnapshot.data() != null) {
        return docSnapshot.data()!;
      }
    } catch (e) {
      // Return empty map on error to fallback to default parameters
    }
    return {};
  }

  // ---------------------------------------------------------------------------
  // DAILY REFRESH ORCHESTRATOR
  // ---------------------------------------------------------------------------

  /// Main entry point triggered on app launch. Runs the daily generation pass
  /// if notifications have not already been created for today.
  Future<void> runDailyNotificationRefresh() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      final alreadyGenerated = await notificationsAlreadyGeneratedToday();
      if (alreadyGenerated) return;

      await clearExpiredNotifications();

      // Fetch user profile
      final userProfile = await _getUserProfileData();

      final String userDepartment = (userProfile['department'] ?? 
                                    userProfile['studentDepartment'] ?? 
                                    '').toString();

      // 🛠️ Calculates level from entry year string (e.g. "2022", "2022/2023")
      final int userLevel = _calculateLevelFromEntryYear(
        userProfile['entryYear'] ?? userProfile['admissionYear'] ?? userProfile['yearOfAdmission']
      );

      final classNotifs = await _classGenerator.generate(
        studentDepartment: userDepartment,
        studentLevel: userLevel,
      );

      final studyNotifs = await _studyGenerator.generate();
      final regNotifs = await _registrationGenerator.generate();

      final allNotifications = [
        ...classNotifs,
        ...studyNotifs,
        ...regNotifs,
      ];

      if (allNotifications.isNotEmpty) {
        await saveNotifications(allNotifications);
        
        for (final notification in allNotifications) {
          if(notification.type == NotificationType.registrationReminder) {
            //Show immediately on app open
            await LocalNotificationService.showImmediateNotification(notification);
          } else {
            // For Class & Study notifications, schedule for their specific start time today
            // Assuming notification.scheduledTime holds the target DateTime (e.g. Today at 10:00 AM)
            final DateTime? targetTime = notification.scheduledTime ?? notification.generatedAt;

            if(targetTime != null && targetTime.isAfter(DateTime.now())) {
              await LocalNotificationService.scheduleNotification(notification: notification, scheduledTime: targetTime);
            }
          }
        }
      } else {
        await _updateLastGeneratedTimestamp();
      }
    // ignore: unused_catch_stack
    } catch (e, stack) {
      // Pass to your error tracking service (e.g., Firebase Crashlytics) if configured
    }
  }

  // -----------------------------------------------------------------------------
  // HELPER METHOD
  // -----------------------------------------------------------------------------

  /// Calculates academic level (100, 200, 300, etc.) from an entry year string/int
  /// by comparing it against the current calendar year.
  int _calculateLevelFromEntryYear(dynamic rawEntryYear) {
    if (rawEntryYear == null) return 100; // Default fallback

    int? entryYear;

    if (rawEntryYear is int) {
      entryYear = rawEntryYear;
    } else if (rawEntryYear is String) {
      // Safely extracts the first 4-digit year (e.g. handles "2022" or "2022/2023")
      final match = RegExp(r'\b\d{4}\b').firstMatch(rawEntryYear);
      if (match != null) {
        entryYear = int.tryParse(match.group(0)!);
      }
    }

    if (entryYear == null) return 100;

    final currentYear = DateTime.now().year;
    
    // Example:
    // Entered 2026 -> (2026 - 2026 + 1) * 100 = 100 Level
    // Entered 2023 -> (2026 - 2023 + 1) * 100 = 400 Level
    final calculatedLevel = (currentYear - entryYear + 1) * 100;

    // Ensure level doesn't fall below 100 for future dates
    return calculatedLevel < 100 ? 100 : calculatedLevel;
  }

  /// Checks if daily notification generation has already been executed today
  Future<bool> notificationsAlreadyGeneratedToday() async {
    try {
      final snapshot = await _metaDocRef.get();
      if (!snapshot.exists || snapshot.data() == null) {
        return false;
      }

      final data = snapshot.data()!;
      final lastGeneratedRaw = data['lastGeneratedAt'];
      if (lastGeneratedRaw == null) return false;

      DateTime lastGeneratedDate;
      if (lastGeneratedRaw is Timestamp) {
        lastGeneratedDate = lastGeneratedRaw.toDate();
      } else if (lastGeneratedRaw is String) {
        lastGeneratedDate = DateTime.tryParse(lastGeneratedRaw) ?? DateTime(1970);
      } else {
        return false;
      }

      final now = DateTime.now();
      return lastGeneratedDate.year == now.year &&
          lastGeneratedDate.month == now.month &&
          lastGeneratedDate.day == now.day;
    } catch (e) {
      // In case of error checking metadata, default to false to allow generation
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // CLEANUP & SAVE OPERATIONS
  // ---------------------------------------------------------------------------

  /// Scans all notification subcollections and deletes items past their expiry date
  Future<void> clearExpiredNotifications() async {
    try {
      final now = DateTime.now();
      final subcollections = [
        NotificationType.classReminder,
        NotificationType.studyReminder,
        NotificationType.registrationReminder,
      ];

      for (final type in subcollections) {
        final collectionRef = _getSubcollectionRef(type);
        final snapshot = await collectionRef.get();

        final batch = _firestore.batch();
        bool hasDeletions = false;

        for (final doc in snapshot.docs) {
          final model = NotificationModel.fromJson(doc.data());
          if (model.expiryDate.isBefore(now)) {
            batch.delete(doc.reference);
            hasDeletions = true;
          }
        }

        if (hasDeletions) {
          await batch.commit();
        }
      }
    } catch (e) {
      throw NotificationException('Failed to clear expired notifications.', e);
    }
  }

  /// Batch writes new notifications to their respective subcollections and updates metadata
  Future<void> saveNotifications(List<NotificationModel> notifications) async {
    try {
      const batchLimit = 500;
      List<WriteBatch> batches = [_firestore.batch()];
      int operationCount = 0;
      int currentBatchIndex = 0;

      for (final notif in notifications) {
        if (operationCount >= batchLimit - 1) {
          batches.add(_firestore.batch());
          currentBatchIndex++;
          operationCount = 0;
        }

        final docRef = _getSubcollectionRef(notif.type).doc(notif.notificationId);
        batches[currentBatchIndex].set(docRef, notif.toJson());
        operationCount++;
      }

      // Commit all document batches
      for (final batch in batches) {
        await batch.commit();
      }

      // Update generation timestamp marker
      await _updateLastGeneratedTimestamp();
    } catch (e) {
      throw NotificationException('Failed to save notifications to Firestore.', e);
    }
  }

  /// Updates the metadata document with today's generation timestamp
  Future<void> _updateLastGeneratedTimestamp() async {
    await _metaDocRef.set({
      'lastGeneratedAt': Timestamp.fromDate(DateTime.now()),
    }, SetOptions(merge: true));
  }
}