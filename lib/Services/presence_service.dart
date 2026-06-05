import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PresenceService {
  static final SupabaseClient _supabase = Supabase.instance.client;
  static RealtimeChannel? _channel;
  static final _controller = StreamController<Set<String>>.broadcast();

  static Future<void> enter() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    _channel = _supabase.channel('online_users');

    _channel!
        .onPresenceSync((_) {
          _emitOnlineUsers();
        })
        .subscribe((_, __) async {
          await _channel!.track({
            'user_id': userId,
            'online_at': DateTime.now().toIso8601String(),
          });
        });
  }

  static void _emitOnlineUsers() {
    try {
      final state = _channel!.presenceState();
      final ids = <String>{};
      for (final presence in state) {
        for (final p in presence.presences) {
          final userId = p.payload['user_id'];
          if (userId != null) ids.add(userId as String);
        }
      }
      debugPrint('Online users: $ids');
      _controller.add(ids);
    } catch (e) {
      debugPrint('Presence error: $e');
    }
  }

  static Future<void> leave() async {
    await _channel?.untrack();
    await _channel?.unsubscribe();
    _channel = null;
    _controller.add({});
  }

  static Stream<Set<String>> onlineUsersStream() => _controller.stream;
}
