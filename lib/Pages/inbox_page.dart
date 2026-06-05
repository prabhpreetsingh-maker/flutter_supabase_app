import 'package:flutter/material.dart';
import 'package:flutter_supabase_app/Services/presence_service.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_page.dart';

class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  final SupabaseClient supabase = Supabase.instance.client;

  final Map<String, Map<String, dynamic>> _profileCache = {};

  Stream<List<Map<String, dynamic>>> _conversationsStream =
      const Stream.empty();

  final TextEditingController _searchController = TextEditingController();

  Map<String, dynamic>? _myProfile;

  String _search = '';

  // Palette
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _bg = Color(0xFFF7F7FA);
  static const Color _surface = Colors.white;
  static const Color _textPrimary = Color(0xFF1A1A2E);
  static const Color _textSecondary = Color(0xFF6B6B80);
  static const Color _divider = Color(0xFFEDEDF2);
  static const Color _online = Color(0xFF22C55E);
  static const Color _unreadBg = Color(0xFF6C63FF);

  @override
  void initState() {
    super.initState();
    _conversationsStream = const Stream.empty();
    _loadMyProfile();
    _initStream();
  }

  Future<void> _initStream() async {
    final currentUserId = supabase.auth.currentUser!.id;

    final participantRows = await supabase
        .from('conversation_participants')
        .select('conversation_id')
        .eq('user_id', currentUserId);

    final convIds = (participantRows as List)
        .map((r) => r['conversation_id'] as String)
        .toList();

    if (!mounted) return;

    if (convIds.isEmpty) return;

    setState(() {
      _conversationsStream = supabase
          .from('conversations')
          .stream(primaryKey: ['id'])
          .inFilter('id', convIds)
          .order('last_message_at', ascending: false)
          .map((data) => List<Map<String, dynamic>>.from(data));
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  Future<Map<String, dynamic>> _getOtherParticipant(
    String conversationId,
  ) async {
    final currentUserId = supabase.auth.currentUser!.id;
    final participants = await supabase
        .from('conversation_participants')
        .select('user_id')
        .eq('conversation_id', conversationId);
    final otherUserId = (participants as List)
        .map((p) => p['user_id'] as String)
        .firstWhere((id) => id != currentUserId, orElse: () => currentUserId);
    return _getProfile(otherUserId);
  }

  Future<void> _startNewConversation() async {
    final currentUserId = supabase.auth.currentUser!.id;

    final users = await supabase
        .from('profiles')
        .select()
        .neq('id', currentUserId);

    if (!mounted) return;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'New Chat',
      barrierColor: Colors.black.withOpacity(0.45),
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, __, ___) {
        return SafeArea(
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: double.infinity,
                height: MediaQuery.of(context).size.height * 0.72,
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: _NewChatSheet(
                    users: List<Map<String, dynamic>>.from(users),
                    onUserSelected: (selectedUser) async {
                      Navigator.pop(context);
                      await _createOrOpenConversation(selectedUser);
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );

        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _createOrOpenConversation(Map<String, dynamic> otherUser) async {
    try {
      final currentUserId = supabase.auth.currentUser!.id;
      final otherUserId = otherUser['id'] as String;

      final myConversations = await supabase
          .from('conversation_participants')
          .select('conversation_id')
          .eq('user_id', currentUserId);

      final myConvIds = (myConversations as List)
          .map((p) => p['conversation_id'] as String)
          .toList();

      if (myConvIds.isNotEmpty) {
        final existing = await supabase
            .from('conversation_participants')
            .select('conversation_id')
            .eq('user_id', otherUserId)
            .inFilter('conversation_id', myConvIds);

        if ((existing as List).isNotEmpty) {
          final convId = existing.first['conversation_id'] as String;
          if (!mounted) return;
          _pushChat(convId, otherUser);
          return;
        }
      }

      final conv = await supabase
          .from('conversations')
          .insert({'last_message': 'Say hello! 👋'})
          .select()
          .single();

      final convId = conv['id'] as String;

      await supabase.from('conversation_participants').insert([
        {'conversation_id': convId, 'user_id': currentUserId},
        {'conversation_id': convId, 'user_id': otherUserId},
      ]);

      if (!mounted) return;
      _pushChat(convId, otherUser);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  void _pushChat(String convId, Map<String, dynamic> otherUser) {
    context.push(
      '/home/chat/$convId',
      extra: otherUser,
    ); // ← was Navigator.push
  }

  Color _hexToColor(String hex) =>
      Color(int.parse(hex.replaceFirst('#', '0xFF')));

  String _formatTime(String? isoString) {
    if (isoString == null) return '';
    final dt = DateTime.parse(isoString).toLocal();
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    if (diff.inDays < 7) {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return days[dt.weekday - 1];
    }
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Future<void> _refresh() async {
    setState(() {});
    await Future.delayed(const Duration(milliseconds: 600));
  }

  @override
  Widget build(BuildContext context) {
    final myColor = _myProfile != null
        ? _hexToColor(_myProfile!['avatar_color'] ?? '#6C63FF')
        : _accent;
    final myInitial = (_myProfile?['username'] ?? 'M')[0].toUpperCase();

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () async {
                      await PresenceService.leave();
                      await supabase.auth.signOut();
                      if (mounted) context.go('/auth');
                    },
                    child: Hero(
                      tag: 'my_profile_avatar',
                      child: CircleAvatar(
                        radius: 20,
                        backgroundColor: myColor,
                        child: Text(
                          myInitial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Messages',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _startNewConversation,
                    style: IconButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(10),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Search bar ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _search = v),
                style: const TextStyle(fontSize: 15, color: _textPrimary),
                decoration: InputDecoration(
                  hintText: 'Search conversations…',
                  hintStyle: const TextStyle(
                    color: _textSecondary,
                    fontSize: 15,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: _textSecondary,
                    size: 20,
                  ),
                  suffixIcon: _search.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: _textSecondary,
                            size: 18,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _search = '');
                            FocusScope.of(context).unfocus();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _accent, width: 1.5),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── Conversation list ───────────────────────────────────
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _conversationsStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: _accent,
                        strokeWidth: 2,
                      ),
                    );
                  }

                  final conversations = snapshot.data ?? [];

                  if (conversations.isEmpty) {
                    return const _EmptyState();
                  }

                  return RefreshIndicator(
                    onRefresh: _refresh,
                    color: _accent,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      itemCount: conversations.length,
                      itemBuilder: (context, i) {
                        final conv = conversations[i];
                        return FutureBuilder<Map<String, dynamic>>(
                          future: _getOtherParticipant(conv['id']),
                          builder: (context, snap) {
                            if (!snap.hasData) {
                              return const _ConversationShimmer();
                            }

                            final otherUser = snap.data!;
                            final username =
                                otherUser['username'] as String? ?? 'User';

                            if (_search.isNotEmpty &&
                                !username.toLowerCase().contains(
                                  _search.toLowerCase(),
                                )) {
                              return const SizedBox.shrink();
                            }

                            final color = _hexToColor(
                              otherUser['avatar_color'] as String? ?? '#6C63FF',
                            );
                            final time = _formatTime(
                              conv['last_message_at'] as String?,
                            );

                            return _ConversationTile(
                              conv: conv,
                              username: username,
                              color: color,
                              time: time,
                              onTap: () => _pushChat(conv['id'], otherUser),
                              currentUserId: supabase.auth.currentUser!.id,
                            );
                          },
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Conversation Tile ────────────────────────────────────────────────────────

class _ConversationTile extends StatelessWidget {
  final Map<String, dynamic> conv;
  final String username;
  final Color color;
  final String time;
  final VoidCallback onTap;
  final String currentUserId;

  const _ConversationTile({
    required this.conv,
    required this.username,
    required this.color,
    required this.time,
    required this.onTap,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    final unreadCount = conv['unread_count'] ?? 0;
    final typingUserId = conv['typing_user_id'] as String?;
    final isTyping = typingUserId != null && typingUserId != currentUserId;
    final hasUnread = unreadCount > 0;

    return Dismissible(
      key: ValueKey(conv['id']),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: Colors.redAccent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) async => false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: _InboxPageState._surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Hero(
                    tag: conv['id'],
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: color.withOpacity(0.15),
                          child: Text(
                            username[0].toUpperCase(),
                            style: TextStyle(
                              color: color,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 1,
                          right: 1,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: _InboxPageState._online,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _InboxPageState._surface,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: hasUnread
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  fontSize: 15,
                                  color: _InboxPageState._textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              time,
                              style: TextStyle(
                                color: hasUnread
                                    ? _InboxPageState._accent
                                    : _InboxPageState._textSecondary,
                                fontSize: 12,
                                fontWeight: hasUnread
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: isTyping
                                  ? const Text(
                                      'Typing…',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: _InboxPageState._accent,
                                        fontSize: 13,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    )
                                  : Text(
                                      conv['last_message'] as String? ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: hasUnread
                                            ? _InboxPageState._textPrimary
                                            : _InboxPageState._textSecondary,
                                        fontSize: 13,
                                        fontWeight: hasUnread
                                            ? FontWeight.w500
                                            : FontWeight.normal,
                                      ),
                                    ),
                            ),
                            if (hasUnread) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _InboxPageState._unreadBg,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  unreadCount.toString(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Empty State ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: _InboxPageState._accent.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.chat_bubble_outline_rounded,
              size: 32,
              color: _InboxPageState._accent,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No conversations yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: _InboxPageState._textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tap the edit button to start chatting.',
            style: TextStyle(
              color: _InboxPageState._textSecondary,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

// ── New Chat Sheet ───────────────────────────────────────────────────────────

class _NewChatSheet extends StatefulWidget {
  final List<Map<String, dynamic>> users;
  final Function(Map<String, dynamic>) onUserSelected;

  const _NewChatSheet({required this.users, required this.onUserSelected});

  @override
  State<_NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends State<_NewChatSheet> {
  String _search = '';
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _hexToColor(String hex) =>
      Color(int.parse(hex.replaceFirst('#', '0xFF')));

  @override
  Widget build(BuildContext context) {
    final filtered = widget.users
        .where(
          (u) => (u['username'] as String).toLowerCase().contains(
            _search.toLowerCase(),
          ),
        )
        .toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.78,
        decoration: const BoxDecoration(
          color: _InboxPageState._bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // handle
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFDDDDE8),
                borderRadius: BorderRadius.circular(20),
              ),
            ),

            // header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'New Message',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        color: _InboxPageState._textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(
                      Icons.close,
                      color: _InboxPageState._textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            // search
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                controller: _controller,
                autofocus: true,
                onChanged: (v) => setState(() => _search = v),
                style: const TextStyle(
                  fontSize: 15,
                  color: _InboxPageState._textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Search people…',
                  hintStyle: const TextStyle(
                    color: _InboxPageState._textSecondary,
                    fontSize: 15,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: _InboxPageState._textSecondary,
                    size: 20,
                  ),
                  suffixIcon: _search.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: _InboxPageState._textSecondary,
                            size: 18,
                          ),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _search = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: _InboxPageState._surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: _InboxPageState._accent,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),

            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No users found',
                        style: TextStyle(color: _InboxPageState._textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final user = filtered[index];
                        final username = user['username'] as String? ?? 'User';
                        final color = _hexToColor(
                          user['avatar_color'] as String? ?? '#6C63FF',
                        );

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: _InboxPageState._surface,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () => widget.onUserSelected(user),
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: color.withOpacity(0.15),
                                      child: Text(
                                        username[0].toUpperCase(),
                                        style: TextStyle(
                                          color: color,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        username,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: _InboxPageState._textPrimary,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: _InboxPageState._textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),

            SizedBox(height: MediaQuery.of(context).padding.bottom + 10),
          ],
        ),
      ),
    );
  }
}

// ── Shimmer placeholder ──────────────────────────────────────────────────────

class _ConversationShimmer extends StatelessWidget {
  const _ConversationShimmer();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _InboxPageState._surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const CircleAvatar(radius: 26, backgroundColor: Color(0xFFEDEDF2)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [_shimmerBox(110, 13), _shimmerBox(32, 11)],
                  ),
                  const SizedBox(height: 8),
                  _shimmerBox(160, 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shimmerBox(double w, double h) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: const Color(0xFFEDEDF2),
      borderRadius: BorderRadius.circular(6),
    ),
  );
}
