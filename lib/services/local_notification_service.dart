import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:student_companion/main.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/notification_model.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  /// Initializes local notification settings and timezone database.
  static Future<void> initialize() async {
    if (kIsWeb) return;

    // 1. Initialize Timezones
    tz.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
    );

    //Listen for notification taps while app is in foreground or background 
    await _notificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.payload != null && response.payload!.isNotEmpty){
          _handleNotificationTap(response.payload!);
        }
      }
    );

    // Request Android 13+ Notification Permission
    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Displays an immediate system alert banner right now.
  static Future<void> showImmediateNotification(
      NotificationModel notification) async {
        if (kIsWeb) return;

    await _notificationsPlugin.show(
      notification.notificationId.hashCode,
      notification.title,
      notification.message,
      _getNotificationDetails(),
    );
  }

  /// Schedules a system push notification to ring at a specific future [scheduledTime].
  static Future<void> scheduleNotification({
    required NotificationModel notification,
    required DateTime scheduledTime,
  }) async {
    if (kIsWeb) return;
    
    // If the event time has already passed today, skip scheduling
    if (scheduledTime.isBefore(DateTime.now())) return;

    // Encode route or notification info into payload string
    final String payload = jsonEncode({
      'type': notification.type.name,
      'id': notification.notificationId,
      'route': '/notifications',
    });

    final tz.TZDateTime tzScheduledTime =
        tz.TZDateTime.from(scheduledTime, tz.local);

    await _notificationsPlugin.zonedSchedule(
      notification.notificationId.hashCode,
      notification.title,
      notification.message,
      tzScheduledTime,
      _getNotificationDetails(),
      payload: payload,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static NotificationDetails _getNotificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        'student_companion_channel',
        'Student Companion Alerts',
        channelDescription: 'Notifications for classes, study sessions, and updates',
        importance: Importance.max,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  /// Extracts routing information from the payload and navigates
  static void _handleNotificationTap(String rawPayload) {
    try {
      final data = jsonDecode(rawPayload) as Map<String, dynamic>;
      final String? route = data['route'];

      if (route != null && navigatorKey.currentState != null) {
        // Navigate to your Notification screen or details page
        navigatorKey.currentState!.pushNamed(route);
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error handling notification tap: $e');
      }
    }
  }

  static Future<void> handleLaunchNotification() async {
    if (kIsWeb) return;

    final NotificationAppLaunchDetails? launchDetails = 
        await _notificationsPlugin.getNotificationAppLaunchDetails();
    
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      final String? payload = launchDetails?.notificationResponse?.payload;
      if(payload != null && payload.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 500), () {
          _handleNotificationTap(payload);
        });
      }
    }
  }
}