import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Notification types supported by the Student Companion system
enum NotificationType {
  classReminder,
  studyReminder,
  registrationReminder,
}

/// Immutable data model representing a generated in-app notification
@immutable
class NotificationModel {
  final String notificationId;
  final String title;
  final String message;
  final NotificationType type;
  final DateTime generatedAt;
  final DateTime expiryDate;
  final DateTime? scheduledTime; // 🔔 Exact trigger time for local OS alarms
  final bool isRead;

  const NotificationModel({
    required this.notificationId,
    required this.title,
    required this.message,
    required this.type,
    required this.generatedAt,
    required this.expiryDate,
    this.scheduledTime,
    this.isRead = false,
  });

  /// Factory constructor for deserializing Firestore maps / JSON
  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      notificationId: json['notificationId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
      type: NotificationType.values.firstWhere(
        (e) => e.name == (json['type'] as String? ?? ''),
        orElse: () => NotificationType.classReminder,
      ),
      generatedAt: _parseDateTime(json['generatedAt']),
      expiryDate: _parseDateTime(json['expiryDate']),
      scheduledTime: json['scheduledTime'] != null
          ? _parseDateTime(json['scheduledTime'])
          : null,
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  /// Serializes model to a Firestore-compatible map using Timestamp objects
  Map<String, dynamic> toJson() {
    return {
      'notificationId': notificationId,
      'title': title,
      'message': message,
      'type': type.name,
      'generatedAt': Timestamp.fromDate(generatedAt),
      'expiryDate': Timestamp.fromDate(expiryDate),
      if (scheduledTime != null)
        'scheduledTime': Timestamp.fromDate(scheduledTime!),
      'isRead': isRead,
    };
  }

  /// Creates a copy of this model with replaced values
  NotificationModel copyWith({
    String? notificationId,
    String? title,
    String? message,
    NotificationType? type,
    DateTime? generatedAt,
    DateTime? expiryDate,
    DateTime? scheduledTime,
    bool? isRead,
  }) {
    return NotificationModel(
      notificationId: notificationId ?? this.notificationId,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      generatedAt: generatedAt ?? this.generatedAt,
      expiryDate: expiryDate ?? this.expiryDate,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      isRead: isRead ?? this.isRead,
    );
  }

  /// Defensive helper to parse DateTime from Firestore Timestamp, String, or Milliseconds
  static DateTime _parseDateTime(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    } else if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value) ?? DateTime.now();
    } else if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return DateTime.now();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is NotificationModel &&
        other.notificationId == notificationId &&
        other.title == title &&
        other.message == message &&
        other.type == type &&
        other.generatedAt == generatedAt &&
        other.expiryDate == expiryDate &&
        other.scheduledTime == scheduledTime &&
        other.isRead == isRead;
  }

  @override
  int get hashCode {
    return Object.hash(
      notificationId,
      title,
      message,
      type,
      generatedAt,
      expiryDate,
      scheduledTime,
      isRead,
    );
  }
}