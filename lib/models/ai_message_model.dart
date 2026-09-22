import 'package:flutter/foundation.dart';

@immutable
class AIMessageModel {
  final String messageId;
  final String role; // 'user' or 'assistant'
  final String content;
  final String? imageUrl;
  final String timestamp;

  const AIMessageModel({
    required this.messageId,
    required this.role,
    required this.content,
    this.imageUrl,
    required this.timestamp,
  });

  factory AIMessageModel.fromJson(Map<String, dynamic> json) {
    return AIMessageModel(
      messageId: json['messageId'] as String? ?? '',
      role: json['role'] as String? ?? 'user',
      content: json['content'] as String? ?? '',
      imageUrl: json['imageUrl'] as String?,
      timestamp: json['timestamp'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'messageId': messageId,
      'role': role,
      'content': content,
      'imageUrl': imageUrl,
      'timestamp': timestamp,
    };
  }

  AIMessageModel copyWith({
    String? messageId,
    String? role,
    String? content,
    String? imageUrl,
    String? timestamp,
  }) {
    return AIMessageModel(
      messageId: messageId ?? this.messageId,
      role: role ?? this.role,
      content: content ?? this.content,
      imageUrl: imageUrl ?? this.imageUrl,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AIMessageModel &&
        other.messageId == messageId &&
        other.role == role &&
        other.content == content &&
        other.imageUrl == imageUrl &&
        other.timestamp == timestamp;
  }

  @override
  int get hashCode {
    return Object.hash(
      messageId,
      role,
      content,
      imageUrl,
      timestamp,
    );
  }
}