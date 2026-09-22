import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../models/ai_chat_model.dart';
import '../models/ai_message_model.dart';
import 'ai_provider.dart';

/// Exception wrapper for domain-level error handling across AI Helper operations
class AIHelperException implements Exception {
  final String message;
  final dynamic originalError;

  AIHelperException(this.message, [this.originalError]);

  @override
  String toString() => 'AIHelperException: $message';
}

/// Orchestration service for chat persistence, message handling, and AI inference.
class AIHelperService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseStorage _storage;
  final AIProvider _aiProvider;

  AIHelperService({
    AIProvider? aiProvider,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseStorage? storage,
  })  : _aiProvider = aiProvider ?? MockAIProvider(),
        _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _storage = storage ?? FirebaseStorage.instance;

  // ---------------------------------------------------------------------------
  // AUTHENTICATION & PATH HELPERS
  // ---------------------------------------------------------------------------

  String get _currentUserId {
    final user = _auth.currentUser;
    if (user == null) {
      throw AIHelperException('User is not authenticated.');
    }
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> get _userChatsRef {
    return _firestore
        .collection('users')
        .doc(_currentUserId)
        .collection('aiChats');
  }

  DocumentReference<Map<String, dynamic>> _chatDocRef(String chatId) {
    return _userChatsRef.doc(chatId);
  }

  CollectionReference<Map<String, dynamic>> _messagesRef(String chatId) {
    return _chatDocRef(chatId).collection('messages');
  }

  // ---------------------------------------------------------------------------
  // CHAT MANAGEMENT
  // ---------------------------------------------------------------------------

  /// Creates a new chat document in Firestore with default "New Chat" title
  Future<String> createChat() async {
    try {
      final docRef = _userChatsRef.doc();
      final now = DateTime.now().toIso8601String();

      final newChat = AIChatModel(
        chatId: docRef.id,
        title: 'New Chat',
        createdAt: now,
        lastMessagePreview: '',
        isPinned: false,
      );

      final chatData = newChat.toJson()..['updatedAt'] = now;

      await docRef.set(chatData);
      return docRef.id;
    } catch (e) {
      throw AIHelperException('Failed to create new chat session.', e);
    }
  }

  /// Fetches all chat sessions for the user, sorted with pinned chats first,
  /// followed by most recently updated.
  Future<List<AIChatModel>> getChats() async {
    try {
      final snapshot = await _userChatsRef
          .orderBy('updatedAt', descending: true)
          .get();

      final chats = snapshot.docs
          .map((doc) => AIChatModel.fromJson(doc.data()))
          .toList();

      // Sort pinned chats to the top while preserving updatedAt descending order
      chats.sort((a, b) {
        if (a.isPinned && !b.isPinned) return -1;
        if (!a.isPinned && b.isPinned) return 1;
        return 0;
      });

      return chats;
    } catch (e) {
      throw AIHelperException('Failed to retrieve chat history.', e);
    }
  }

  /// Toggles or updates the pinned status of a chat session
  Future<void> togglePinChat({
    required String chatId,
    required bool isPinned,
  }) async {
    try {
      await _chatDocRef(chatId).update({
        'isPinned': isPinned,
      });
    } catch (e) {
      throw AIHelperException('Failed to update pin status for chat: $chatId', e);
    }
  }

  /// Deletes a chat document along with all nested messages inside its subcollection
  Future<void> deleteChat(String chatId) async {
    try {
      final messagesSnapshot = await _messagesRef(chatId).get();

      // Chunk subcollection deletion in batches of 500 (Firestore batch limit)
      const batchLimit = 500;
      final docs = messagesSnapshot.docs;

      for (int i = 0; i < docs.length; i += batchLimit) {
        final batch = _firestore.batch();
        final chunk = docs.sublist(
          i,
          i + batchLimit > docs.length ? docs.length : i + batchLimit,
        );
        for (final doc in chunk) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }

      // Delete parent chat document
      await _chatDocRef(chatId).delete();
    } catch (e) {
      throw AIHelperException('Failed to delete chat: $chatId', e);
    }
  }

  // ---------------------------------------------------------------------------
  // MESSAGE MANAGEMENT
  // ---------------------------------------------------------------------------

  /// Fetches all messages within a given chat ordered chronologically ascending
  Future<List<AIMessageModel>> getMessages(String chatId) async {
    try {
      final snapshot = await _messagesRef(chatId)
          .orderBy('timestamp', descending: true)
          .get();

      final messages = snapshot.docs
          .map((doc) => AIMessageModel.fromJson(doc.data()))
          .toList();

      // Ensure chronological ascending ordering (oldest first)
      messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return messages;
    } catch (e) {
      throw AIHelperException('Failed to fetch messages for chat: $chatId', e);
    }
  }

  /// Saves user text message, gets response from AI provider, and updates chat metadata
  Future<void> sendTextMessage({
    required String chatId,
    required String message,
  }) async {
    final trimmedMessage = message.trim();
    if (trimmedMessage.isEmpty) {
      throw AIHelperException('Message content cannot be empty.');
    }

    try {
      final now = DateTime.now().toIso8601String();

      // 1. Generate & Save User Message
      final userMessageRef = _messagesRef(chatId).doc();
      final userMessage = AIMessageModel(
        messageId: userMessageRef.id,
        role: 'user',
        content: trimmedMessage,
        timestamp: now,
      );

      await userMessageRef.set(userMessage.toJson());

      // 2. Conditionally update title on first user message
      await _maybeAutoUpdateTitle(chatId: chatId, firstMessageContent: trimmedMessage);

      // 3. Update parent chat preview/updatedAt
      await _updateChatMetadata(
        chatId: chatId,
        lastPreview: trimmedMessage,
        timestamp: now,
      );

      // 4. Request AI Response from pluggable provider
      final aiResponseText = await _aiProvider.sendText(trimmedMessage);
      final aiTimestamp = DateTime.now().toIso8601String();

      // 5. Save Assistant Message
      final assistantMessageRef = _messagesRef(chatId).doc();
      final assistantMessage = AIMessageModel(
        messageId: assistantMessageRef.id,
        role: 'assistant',
        content: aiResponseText,
        timestamp: aiTimestamp,
      );

      await assistantMessageRef.set(assistantMessage.toJson());

      // 6. Update parent chat preview/updatedAt with assistant response
      await _updateChatMetadata(
        chatId: chatId,
        lastPreview: aiResponseText,
        timestamp: aiTimestamp,
      );
    } catch (e) {
      if (e is AIHelperException) rethrow;
      throw AIHelperException('Failed to process text message.', e);
    }
  }

  /// Uploads image attachment, saves user message, requests image analysis, and persists response
  Future<void> sendImageMessage({
    required String chatId,
    required Uint8List imageBytes,
    required String prompt,
  }) async {
    final trimmedPrompt = prompt.trim().isEmpty ? 'Analyze this image' : prompt.trim();

    try {
      final userMessageRef = _messagesRef(chatId).doc();
      final now = DateTime.now().toIso8601String();

      // 1. Upload image attachment to Firebase Storage
      final imageUrl = await uploadImage(
        chatId: chatId,
        messageId: userMessageRef.id,
        imageBytes: imageBytes,
      );

      // 2. Save User Image Message
      final userMessage = AIMessageModel(
        messageId: userMessageRef.id,
        role: 'user',
        content: trimmedPrompt,
        imageUrl: imageUrl,
        timestamp: now,
      );

      await userMessageRef.set(userMessage.toJson());

      // 3. Conditionally update title
      await _maybeAutoUpdateTitle(chatId: chatId, firstMessageContent: trimmedPrompt);

      // 4. Update parent chat preview
      await _updateChatMetadata(
        chatId: chatId,
        lastPreview: '[Image] $trimmedPrompt',
        timestamp: now,
      );

      // 5. Perform AI Image Analysis via Pluggable Provider
      final aiResponseText = await _aiProvider.analyzeImage(
        imageBytes: imageBytes,
        prompt: trimmedPrompt,
      );

      final aiTimestamp = DateTime.now().toIso8601String();

      // 6. Save Assistant Response Message
      final assistantMessageRef = _messagesRef(chatId).doc();
      final assistantMessage = AIMessageModel(
        messageId: assistantMessageRef.id,
        role: 'assistant',
        content: aiResponseText,
        timestamp: aiTimestamp,
      );

      await assistantMessageRef.set(assistantMessage.toJson());

      // 7. Final Chat Metadata Sync
      await _updateChatMetadata(
        chatId: chatId,
        lastPreview: aiResponseText,
        timestamp: aiTimestamp,
      );
    } catch (e) {
      if (e is AIHelperException) rethrow;
      throw AIHelperException('Failed to process image message.', e);
    }
  }

  // ---------------------------------------------------------------------------
  // FIREBASE STORAGE HELPER
  // ---------------------------------------------------------------------------

  /// Uploads binary image data to Firebase Storage and returns the public download URL
  Future<String> uploadImage({
    required String chatId,
    required String messageId,
    required Uint8List imageBytes,
  }) async {
    try {
      final path = 'users/$_currentUserId/aiChats/$chatId/images/$messageId.jpg';
      final storageRef = _storage.ref().child(path);

      final uploadTask = await storageRef.putData(
        imageBytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );

      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      throw AIHelperException('Failed to upload image attachment to storage.', e);
    }
  }

  // ---------------------------------------------------------------------------
  // PRIVATE UTILITY METHODS
  // ---------------------------------------------------------------------------

  /// Sets chat title from initial user message if title is currently "New Chat"
  Future<void> _maybeAutoUpdateTitle({
    required String chatId,
    required String firstMessageContent,
  }) async {
    final chatDoc = await _chatDocRef(chatId).get();
    if (!chatDoc.exists) return;

    final currentTitle = chatDoc.data()?['title'] as String? ?? 'New Chat';

    if (currentTitle == 'New Chat') {
      final generatedTitle = _generateTitle(firstMessageContent);
      await _chatDocRef(chatId).update({'title': generatedTitle});
    }
  }

  /// Truncates prompt to maximum 40 characters and strips line breaks
  String _generateTitle(String input) {
    final cleanString = input.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (cleanString.length <= 40) {
      return cleanString;
    }
    return '${cleanString.substring(0, 37)}...';
  }

  /// Updates lastMessagePreview and updatedAt timestamp on the parent chat document
  Future<void> _updateChatMetadata({
    required String chatId,
    required String lastPreview,
    required String timestamp,
  }) async {
    await _chatDocRef(chatId).set({
      'lastMessagePreview': lastPreview,
      'updatedAt': timestamp,
    }, SetOptions(merge: true));
  }
}