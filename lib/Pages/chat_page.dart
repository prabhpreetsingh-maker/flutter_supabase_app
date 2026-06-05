import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_supabase_app/Services/presence_service.dart';
import 'package:flutter_supabase_app/utils/debouncer.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatPage extends StatefulWidget {
  final String conversationId;
  final Map<String, dynamic> otherUser;

  const ChatPage({
    super.key,
    required this.conversationId,
    required this.otherUser,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final SupabaseClient supabase = Supabase.instance.client;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final Map<String, Map<String, dynamic>> _profileCache = {};

  late final Stream<List<Map<String, dynamic>>> _messagesStream;
  bool _isTyping = false;
  Map<String, dynamic>? _myProfile;

  final _typingDebouncer = Debouncer(delay: const Duration(milliseconds: 400));
  bool _iAmTypingInSupabase = false;

  @override
  void initState() {
    super.initState();
    _messagesStream = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: true)
        .map((data) {
          // debugPrint(const JsonEncoder.withIndent('  ').convert(data));
          return data;
        });

    _loadMyProfile();
    _resetUnreadCount();

    _messageController.addListener(() {
      final typing = _messageController.text.trim().isNotEmpty;
      if (typing != _isTyping) setState(() => _isTyping = typing);

      if (typing) {
        _setTyping(true);
        _typingDebouncer.run(() => _setTyping(false));
      } else {
        _typingDebouncer.cancel();
        _setTyping(false);
      }
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _typingDebouncer.dispose();
    _setTyping(false);
    super.dispose();
  }

  Future<void> _setTyping(bool isTyping) async {
    if (_iAmTypingInSupabase == isTyping) return;
    _iAmTypingInSupabase = isTyping;

    final myId = supabase.auth.currentUser!.id;
    await supabase
        .from('conversations')
        .update({'typing_user_id': isTyping ? myId : null})
        .eq('id', widget.conversationId);
  }

  Future<void> _resetUnreadCount() async {
    final myId = supabase.auth.currentUser!.id;

    await supabase
        .from('conversations')
        .update({'unread_count': 0})
        .eq('id', widget.conversationId);

    await supabase
        .from('messages')
        .update({'is_read': true})
        .eq('conversation_id', widget.conversationId)
        .neq('user_id', myId)
        .eq('is_read', false);
  }

  Future<void> _loadMyProfile() async {
    final userId = supabase.auth.currentUser!.id;
    final data = await supabase
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    if (mounted) setState(() => _myProfile = data);
  }

  Future<Map<String, dynamic>> _getProfile(String userId) async {
    if (_profileCache.containsKey(userId)) return _profileCache[userId]!;
    final data = await supabase
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    _profileCache[userId] = data;
    return data;
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty) return;

    HapticFeedback.lightImpact();
    _messageController.clear();
    setState(() => _isTyping = false);

    await supabase.from('messages').insert({
      'user_id': supabase.auth.currentUser!.id,
      'content': content,
      'conversation_id': widget.conversationId,
    });

    await supabase
        .from('conversations')
        .update({
          'last_message': content,
          'last_message_at': DateTime.now().toIso8601String(),
        })
        .eq('id', widget.conversationId);

    _typingDebouncer.cancel();
    _setTyping(false);

    _scrollToBottom();
  }

  Future<void> _sendImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final fileName =
        '${supabase.auth.currentUser!.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    await supabase.storage.from('chat-images').uploadBinary(fileName, bytes);
    final imageUrl = supabase.storage
        .from('chat-images')
        .getPublicUrl(fileName);

    await supabase.from('messages').insert({
      'user_id': supabase.auth.currentUser!.id,
      'content': '📷 Image',
      'image_url': imageUrl,
      'conversation_id': widget.conversationId,
    });

    await supabase
        .from('conversations')
        .update({
          'last_message': '📷 Image',
          'last_message_at': DateTime.now().toIso8601String(),
        })
        .eq('id', widget.conversationId);

    _scrollToBottom();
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

  void _onLongPressMessage(String content) {
    HapticFeedback.mediumImpact();
    Clipboard.setData(ClipboardData(text: content));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Message copied'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF3C3C43),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Color _hexToColor(String hex) =>
      Color(int.parse(hex.replaceFirst('#', '0xFF')));

  List<dynamic> _groupMessages(List<Map<String, dynamic>> messages) {
    final List<dynamic> grouped = [];
    String? lastDate;
    for (final msg in messages) {
      final dt = DateTime.parse(msg['created_at'] as String).toLocal();
      final dateStr = _formatDate(dt);
      if (dateStr != lastDate) {
        grouped.add({'type': 'date', 'label': dateStr});
        lastDate = dateStr;
      }
      grouped.add({'type': 'message', 'data': msg});
    }
    return grouped;
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = supabase.auth.currentUser!.id;

    final otherColor = _hexToColor(
      widget.otherUser['avatar_color'] as String? ?? '#6C63FF',
    );

    final otherName = widget.otherUser['username'] as String? ?? 'User';

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F7FB),

        // ───────────────── APP BAR ─────────────────
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(72),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              border: Border(
                bottom: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    // Back
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F3F8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          CupertinoIcons.chevron_left,
                          color: Color(0xFF1A1A2E),
                          size: 20,
                        ),
                      ),
                    ),

                    const SizedBox(width: 12),

                    // User Info
                    Expanded(
                      child: Row(
                        children: [
                          Hero(
                            tag: widget.conversationId,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CircleAvatar(
                                  radius: 23,
                                  backgroundColor: otherColor.withValues(
                                    alpha: 0.16,
                                  ),
                                  child: Text(
                                    otherName[0].toUpperCase(),
                                    style: TextStyle(
                                      color: otherColor,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  ),
                                ),

                                Positioned(
                                  right: 0,
                                  bottom: 1,
                                  child: StreamBuilder<Set<String>>(
                                    stream: PresenceService.onlineUsersStream(),
                                    builder: (context, snap) {
                                      final isOnline =
                                          snap.data?.contains(
                                            widget.otherUser['id'] as String,
                                          ) ??
                                          false;
                                      return Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: isOnline
                                              ? const Color(0xFF22C55E)
                                              : const Color(0xFFBBBBBB),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 2,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 12),

                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  otherName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1A1A2E),
                                    letterSpacing: -0.2,
                                  ),
                                ),

                                const SizedBox(height: 2),

                                StreamBuilder<List<Map<String, dynamic>>>(
                                  stream: supabase
                                      .from('conversations')
                                      .stream(primaryKey: ['id'])
                                      .eq('id', widget.conversationId),
                                  builder: (context, snap) {
                                    final myId = supabase.auth.currentUser!.id;
                                    final typingUserId =
                                        snap
                                                .data
                                                ?.firstOrNull?['typing_user_id']
                                            as String?;
                                    final otherIsTyping =
                                        typingUserId != null &&
                                        typingUserId != myId;

                                    if (otherIsTyping) {
                                      return AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        child: Text(
                                          'Typing...',
                                          key: const ValueKey('typing'),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF6C63FF),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      );
                                    }

                                    // Show presence when not typing
                                    return StreamBuilder<Set<String>>(
                                      stream:
                                          PresenceService.onlineUsersStream(),
                                      builder: (context, presenceSnap) {
                                        final isOnline =
                                            presenceSnap.data?.contains(
                                              widget.otherUser['id'] as String,
                                            ) ??
                                            false;
                                        return AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 300,
                                          ),
                                          child: Text(
                                            isOnline ? 'Active now' : 'Offline',
                                            key: ValueKey(isOnline),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isOnline
                                                  ? const Color(0xFF22C55E)
                                                  : const Color(0xFF7B7B93),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // More button
                    GestureDetector(
                      onTap: () {},
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F3F8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          CupertinoIcons.ellipsis,
                          color: Color(0xFF1A1A2E),
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ───────────────── BODY ─────────────────
        body: Column(
          children: [
            // Messages
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _messagesStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CupertinoActivityIndicator(radius: 12),
                    );
                  }

                  final messages = snapshot.data ?? [];

                  if (messages.isEmpty) {
                    return _EmptyChat(
                      otherName: otherName,
                      otherColor: otherColor,
                    );
                  }

                  final grouped = _groupMessages(messages);

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _scrollToBottom();
                    _resetUnreadCount();
                  });

                  return ListView.builder(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 20),
                    itemCount: grouped.length,
                    itemBuilder: (context, index) {
                      final item = grouped[index];

                      if (item['type'] == 'date') {
                        return _DateSeparator(label: item['label'] as String);
                      }

                      final msg = item['data'] as Map<String, dynamic>;

                      final isMe = msg['user_id'] == currentUserId;

                      bool isLastInGroup = true;

                      if (index < grouped.length - 1) {
                        final next = grouped[index + 1];

                        if (next['type'] == 'message') {
                          final nextMsg = next['data'] as Map<String, dynamic>;

                          isLastInGroup = nextMsg['user_id'] != msg['user_id'];
                        }
                      }

                      bool isFirstInGroup = true;

                      if (index > 0) {
                        final prev = grouped[index - 1];

                        if (prev['type'] == 'message') {
                          final prevMsg = prev['data'] as Map<String, dynamic>;

                          isFirstInGroup = prevMsg['user_id'] != msg['user_id'];
                        }
                      }

                      return FutureBuilder<Map<String, dynamic>>(
                        future: _getProfile(msg['user_id'] as String),
                        builder: (context, profileSnap) {
                          final profile = profileSnap.data;

                          return _MessageBubble(
                            message: msg,
                            isMe: isMe,
                            username: profile?['username'] as String? ?? '...',
                            avatarColor:
                                profile?['avatar_color'] as String? ??
                                '#6C63FF',
                            isLastInGroup: isLastInGroup,
                            isFirstInGroup: isFirstInGroup,
                            myProfile: _myProfile,
                            onLongPress: () => _onLongPressMessage(
                              msg['content'] as String? ?? '',
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),

            // Input
            _buildInputBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          border: Border(
            top: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 20,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Attach
            GestureDetector(
              onTap: _sendImage,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3F8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  CupertinoIcons.photo,
                  color: Color(0xFF6C63FF),
                  size: 20,
                ),
              ),
            ),

            const SizedBox(width: 10),

            // Input
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                constraints: const BoxConstraints(
                  minHeight: 50,
                  maxHeight: 140,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F8FC),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _focusNode.hasFocus
                        ? const Color(0xFF6C63FF)
                        : Colors.transparent,
                    width: 1.2,
                  ),
                ),
                child: TextField(
                  controller: _messageController,
                  focusNode: _focusNode,
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF1A1A2E),
                    height: 1.35,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Type a message...',
                    hintStyle: TextStyle(
                      color: Color(0xFF9A9AAF),
                      fontSize: 15,
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  onSubmitted: (_) => _sendMessage(),
                ),
              ),
            ),

            const SizedBox(width: 10),

            // Send button
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: _isTyping
                  ? GestureDetector(
                      key: const ValueKey('send'),
                      onTap: _sendMessage,
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF7C72FF), Color(0xFF6C63FF)],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFF6C63FF,
                              ).withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          CupertinoIcons.arrow_up,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    )
                  : Container(
                      key: const ValueKey('placeholder'),
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F3F8),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        CupertinoIcons.waveform,
                        color: Color(0xFF9A9AAF),
                        size: 20,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty chat ────────────────────────────────────────────────────────────────

class _EmptyChat extends StatelessWidget {
  final String otherName;
  final Color otherColor;

  const _EmptyChat({required this.otherName, required this.otherColor});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 40,
            backgroundColor: otherColor,
            child: Text(
              otherName[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            otherName,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 20,
              letterSpacing: -0.3,
              color: Color(0xFF000000),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Say hello! 👋',
            style: TextStyle(color: Color(0xFF8E8E93), fontSize: 15),
          ),
        ],
      ),
    );
  }
}

// ── Date separator ────────────────────────────────────────────────────────────

class _DateSeparator extends StatelessWidget {
  final String label;
  const _DateSeparator({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF7B7B93),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Message bubble ────────────────────────────────────────────────────────────

class _MessageBubble extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isMe;
  final String username;
  final String avatarColor;
  final bool isLastInGroup;
  final bool isFirstInGroup;
  final Map<String, dynamic>? myProfile;
  final VoidCallback onLongPress;

  const _MessageBubble({
    required this.message,
    required this.isMe,
    required this.username,
    required this.avatarColor,
    required this.isLastInGroup,
    required this.isFirstInGroup,
    required this.myProfile,
    required this.onLongPress,
  });

  Color _hexToColor(String hex) =>
      Color(int.parse(hex.replaceFirst('#', '0xFF')));

  @override
  Widget build(BuildContext context) {
    final otherColor = _hexToColor(avatarColor);
    final myColor = myProfile != null
        ? _hexToColor(myProfile!['avatar_color'] as String? ?? '#007AFF')
        : const Color(0xFF007AFF);

    // iMessage: outgoing = blue, incoming = light gray
    const myBubbleColor = Color(0xFF007AFF);
    const theirBubbleColor = Color(0xFFE5E5EA);
    // Modern bubble colors
    final bubbleColor = isMe ? const Color(0xFF6C63FF) : Colors.white;

    final textColor = isMe ? Colors.white : const Color(0xFF1A1A2E);

    // Tail: slight flattening on the "tail" corner of last bubble
    const double r = 18;
    const double rTail = 4;
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(r),
      topRight: const Radius.circular(r),
      bottomLeft: Radius.circular(isMe ? r : (isLastInGroup ? rTail : r)),
      bottomRight: Radius.circular(isMe ? (isLastInGroup ? rTail : r) : r),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: isLastInGroup ? 10 : 2,
        left: isMe ? 56 : 0,
        right: isMe ? 0 : 56,
      ),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Other user avatar (last in group only)
          if (!isMe) ...[
            SizedBox(
              width: 28,
              child: isLastInGroup
                  ? CircleAvatar(
                      radius: 13,
                      backgroundColor: otherColor,
                      child: Text(
                        username.isNotEmpty ? username[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : const SizedBox(),
            ),
            const SizedBox(width: 4),
          ],

          // Bubble + timestamp
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Column(
                crossAxisAlignment: isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: bubbleColor,
                      borderRadius: borderRadius,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Image
                        if (message['image_url'] != null) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              message['image_url'] as String,
                              width: 200,
                              fit: BoxFit.cover,
                              loadingBuilder: (_, child, progress) =>
                                  progress == null
                                  ? child
                                  : SizedBox(
                                      width: 200,
                                      height: 150,
                                      child: Center(
                                        child: CupertinoActivityIndicator(
                                          color: isMe
                                              ? Colors.white
                                              : const Color(0xFF8E8E93),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],

                        // Text
                        Text(
                          message['content'] as String? ?? '',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 16,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Timestamp shown only on last in group
                  if (isLastInGroup)
                    Padding(
                      padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatTime(message['created_at'] as String?),
                            style: const TextStyle(
                              color: Color(0xFF8E8E93),
                              fontSize: 11,
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 3),
                            Icon(
                              message['is_read'] == true
                                  ? CupertinoIcons.check_mark_circled_solid
                                  : CupertinoIcons.check_mark_circled,
                              size: 12,
                              color: message['is_read'] == true
                                  ? const Color(0xFF6C63FF)
                                  : const Color(0xFFB0B0B0),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),

          // My avatar (last in group only)
          if (isMe) ...[
            const SizedBox(width: 4),
            SizedBox(
              width: 28,
              child: isLastInGroup
                  ? CircleAvatar(
                      radius: 13,
                      backgroundColor: myColor,
                      child: Text(
                        (myProfile?['username'] as String? ?? 'M').isNotEmpty
                            ? (myProfile?['username'] as String? ?? 'M')[0]
                                  .toUpperCase()
                            : 'M',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : const SizedBox(),
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(String? isoString) {
    if (isoString == null) return '';
    final dt = DateTime.parse(isoString).toLocal();
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
