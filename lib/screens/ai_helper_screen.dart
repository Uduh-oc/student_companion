import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/ai_chat_model.dart';
import '../models/ai_message_model.dart';
import '../services/ai_helper_service.dart';

class AIHelperScreen extends StatefulWidget {
  final AIHelperService? aiHelperService;

  const AIHelperScreen({
    super.key,
    this.aiHelperService,
  });

  @override
  State<AIHelperScreen> createState() => _AIHelperScreenState();
}

class _AIHelperScreenState extends State<AIHelperScreen> {
  late final AIHelperService _aiService;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ImagePicker _picker = ImagePicker();

  List<AIChatModel> _chats = [];
  List<AIMessageModel> _messages = [];
  String? _currentChatId;

  bool _isChatsLoading = false;
  bool _isMessagesLoading = false;
  bool _isSending = false;
  Uint8List? _selectedImageBytes;

  // Exact UI Color Palette
  static const Color _backgroundColor = Color(0xFFEFEFEF);
  static const Color _accentBeige = Color(0xFFF1D5BD);
  static const Color _primaryTextColor = Color(0xFF231F20);
  static const Color _subtextColor = Color(0xFF8A7563);
  static const Color _inputBoxColor = Color(0xFFDCDCDC);

  @override
  void initState() {
    super.initState();
    _aiService = widget.aiHelperService ?? AIHelperService();
    _initialLoad();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // DATA INITIALIZATION & LIFECYCLE
  // ---------------------------------------------------------------------------

  Future<void> _initialLoad() async {
    await _loadChats();
    if (_chats.isNotEmpty) {
      _selectChat(_chats.first.chatId);
    } else {
      await _createNewChat();
    }
  }

  Future<void> _loadChats() async {
    setState(() => _isChatsLoading = true);
    try {
      final chats = await _aiService.getChats();
      
      // Sort: Pinned chats first, then newest first
      chats.sort((a, b) {
        if (a.isPinned && !b.isPinned) return -1;
        if (!a.isPinned && b.isPinned) return 1;
        return b.createdAt.compareTo(a.createdAt);
      });

      if (mounted) {
        setState(() {
          _chats = chats;
          _isChatsLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isChatsLoading = false);
        _showSnackBar('Failed to load chat history.');
      }
    }
  }

  Future<void> _loadMessages(String chatId) async {
    setState(() => _isMessagesLoading = true);
    try {
      final messages = await _aiService.getMessages(chatId);
      if (mounted) {
        setState(() {
          _messages = messages;
          _isMessagesLoading = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isMessagesLoading = false);
        _showSnackBar('Failed to load messages.');
      }
    }
  }

  Future<void> _createNewChat() async {
    try {
      final newChatId = await _aiService.createChat();
      await _loadChats();
      _selectChat(newChatId);
      if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
        Navigator.pop(context);
      }
    } catch (e) {
      _showSnackBar('Could not create a new chat session.');
    }
  }

  void _selectChat(String chatId) {
    setState(() {
      _currentChatId = chatId;
      _messages = [];
      _selectedImageBytes = null;
    });
    _loadMessages(chatId);
  }

  // ---------------------------------------------------------------------------
  // CHAT MANAGEMENT (PIN / DELETE)
  // ---------------------------------------------------------------------------

  Future<void> _togglePinChat(AIChatModel chat) async {
    try {
      await _aiService.togglePinChat(chatId: chat.chatId, isPinned: !chat.isPinned);
      await _loadChats();
      _showSnackBar(chat.isPinned ? 'Chat unpinned' : 'Chat pinned');
    } catch (e) {
      _showSnackBar('Failed to update pin status.');
    }
  }

  Future<void> _deleteChat(AIChatModel chat) async {
    try {
      await _aiService.deleteChat(chat.chatId);
      await _loadChats();

      // If deleted active chat, select another or create a new chat
      if (chat.chatId == _currentChatId) {
        if (_chats.isNotEmpty) {
          _selectChat(_chats.first.chatId);
        } else {
          await _createNewChat();
        }
      }
      _showSnackBar('Chat deleted');
    } catch (e) {
      _showSnackBar('Failed to delete chat.');
    }
  }

  void _showChatOptionsMenu(AIChatModel chat) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _subtextColor.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                
                // Pin / Unpin Option
                ListTile(
                  leading: Icon(
                    chat.isPinned
                        ? Icons.push_pin_outlined
                        : Icons.push_pin_rounded,
                    color: _primaryTextColor,
                  ),
                  title: Text(
                    chat.isPinned ? 'Unpin Chat' : 'Pin Chat',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _primaryTextColor,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _togglePinChat(chat);
                  },
                ),

                // Delete Option
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'Delete Chat',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.redAccent,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _deleteChat(chat);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // MESSAGE & ATTACHMENT ACTIONS
  // ---------------------------------------------------------------------------

  Future<void> _pickImage() async {
    try {
      final XFile? file = await _picker.pickImage(source: ImageSource.gallery);
      if (file != null) {
        final bytes = await file.readAsBytes();
        setState(() {
          _selectedImageBytes = bytes;
        });
      }
    } catch (e) {
      _showSnackBar('Unable to pick image attachment.');
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty && _selectedImageBytes == null) return;
    if (_currentChatId == null || _isSending) return;

    final chatId = _currentChatId!;
    final imageBytes = _selectedImageBytes;

    _messageController.clear();
    setState(() {
      _selectedImageBytes = null;
      _isSending = true;
    });

    try {
      if (imageBytes != null) {
        await _aiService.sendImageMessage(
          chatId: chatId,
          imageBytes: imageBytes,
          prompt: text.isEmpty ? 'Analyze this image' : text,
        );
      } else {
        await _aiService.sendTextMessage(
          chatId: chatId,
          message: text,
        );
      }

      await _loadMessages(chatId);
      await _loadChats();
    } catch (e) {
      _showSnackBar('Failed to send message.');
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MAIN BUILDERS
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _backgroundColor,
      drawer: _buildDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(child: _buildChatBody()),
            if (_selectedImageBytes != null) _buildImagePreviewBar(),
            _buildInputBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.only(left: 16.0, top: 12.0, bottom: 8.0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GestureDetector(
          onTap: () => _scaffoldKey.currentState?.openDrawer(),
          child: Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: _accentBeige,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.menu_rounded,
              color: _primaryTextColor,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChatBody() {
    if (_isMessagesLoading && _messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: _subtextColor),
      );
    }

    if (_messages.isEmpty) {
      return const Center(
        child: Text(
          'Ask anything to start learning...',
          style: TextStyle(
            fontSize: 16,
            color: _subtextColor,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      itemCount: _messages.length + (_isSending ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _messages.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _subtextColor,
                ),
              ),
            ),
          );
        }

        final msg = _messages[index];
        final isUser = msg.role == 'user';

        return Padding(
          padding: const EdgeInsets.only(bottom: 16.0),
          child: isUser ? _buildUserBubble(msg) : _buildAssistantResponse(msg),
        );
      },
    );
  }

  Widget _buildUserBubble(AIMessageModel msg) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
        decoration: const BoxDecoration(
          color: _accentBeige,
          borderRadius: BorderRadius.all(Radius.circular(22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (msg.imageUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  msg.imageUrl!,
                  height: 180,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              msg.content,
              style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                color: _primaryTextColor,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssistantResponse(AIMessageModel msg) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.9,
        ),
        child: Text(
          msg.content,
          style: const TextStyle(
            fontSize: 15.5,
            height: 1.45,
            color: _primaryTextColor,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreviewBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                _selectedImageBytes!,
                height: 70,
                width: 70,
                fit: BoxFit.cover,
              ),
            ),
            Positioned(
              right: 2,
              top: 2,
              child: GestureDetector(
                onTap: () => setState(() => _selectedImageBytes = null),
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(2),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              decoration: BoxDecoration(
                color: _inputBoxColor,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: _primaryTextColor,
                      size: 24,
                    ),
                    onPressed: _pickImage,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: '',
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: _accentBeige,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_upward_rounded,
                color: _primaryTextColor,
                size: 26,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SIDE DRAWER WITH LONG PRESS MODAL TRIGGER
  // ---------------------------------------------------------------------------

  Widget _buildDrawer() {
    return Drawer(
      width: MediaQuery.of(context).size.width * 0.78,
      backgroundColor: _backgroundColor,
      elevation: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: const [
                  Text(
                    'AI Helper',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: _primaryTextColor,
                    ),
                  ),
                  Text(
                    'Powered by Google Gemini',
                    style: TextStyle(
                      fontSize: 11,
                      color: _subtextColor,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const Text(
                'Recent',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: _primaryTextColor,
                ),
              ),
              const SizedBox(height: 14),

              // Chat List
              Expanded(
                child: _isChatsLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: _subtextColor),
                      )
                    : ListView.builder(
                        itemCount: _chats.length,
                        itemBuilder: (context, index) {
                          final chat = _chats[index];
                          final isSelected = chat.chatId == _currentChatId;

                          return GestureDetector(
                            onTap: () {
                              _selectChat(chat.chatId);
                              Navigator.pop(context);
                            },
                            onLongPress: () => _showChatOptionsMenu(chat),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10.0),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16.0,
                                vertical: 12.0,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? _accentBeige
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      chat.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: _primaryTextColor,
                                      ),
                                    ),
                                  ),
                                  if (chat.isPinned) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.push_pin_rounded,
                                      size: 16,
                                      color: _subtextColor,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),

              // New Chat Button
              GestureDetector(
                onTap: _createNewChat,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  decoration: BoxDecoration(
                    color: _accentBeige,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(
                        Icons.mark_chat_unread_outlined,
                        color: _primaryTextColor,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'New Chat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _primaryTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}