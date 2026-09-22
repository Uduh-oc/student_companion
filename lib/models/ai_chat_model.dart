import 'package:flutter/foundation.dart';

@immutable
class AIChatModel {
  final String chatId;
  final String title;
  final String createdAt;
  final String lastMessagePreview;
  final bool isPinned;

  const AIChatModel({
    required this.chatId,
    required this.title,
    required this.createdAt,
    required this.lastMessagePreview,
    this.isPinned = false,
  });

  factory AIChatModel.fromJson(Map<String, dynamic> json) {
    return AIChatModel(
      chatId: json['chatId'] as String? ?? '',
      title: json['title'] as String? ?? 'New Chat',
      createdAt: json['createdAt'] as String? ?? '',
      lastMessagePreview: json['lastMessagePreview'] as String? ?? '',
      isPinned: json['isPinned'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'chatId': chatId,
      'title': title,
      'createdAt': createdAt,
      'lastMessagePreview': lastMessagePreview,
      'isPinned' : isPinned,
    };
  }

  AIChatModel copyWith({
    String? chatId,
    String? title,
    String? createdAt,
    String? updatedAt,
    String? lastMessagePreview,
    bool? isPinned,
  }) {
    return AIChatModel(
      chatId: chatId ?? this.chatId,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      isPinned: isPinned ?? this.isPinned,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AIChatModel &&
        other.chatId == chatId &&
        other.title == title &&
        other.createdAt == createdAt &&
        other.lastMessagePreview == lastMessagePreview;
  }

  @override
  int get hashCode {
    return Object.hash(
      chatId,
      title,
      createdAt,
      lastMessagePreview,
    );
  }
}