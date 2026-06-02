// lib/Services/notification_service.dart
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart'; // ← added
import 'package:supabase_flutter/supabase_flutter.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('>>> Background message: ${message.messageId}');
}

class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final SupabaseClient _supabase = Supabase.instance.client;

  static Future<void> initialize(BuildContext context) async {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: false,
      sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;

    await _saveToken();
    _messaging.onTokenRefresh.listen(_updateToken);

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      if (context.mounted) _handleMessageTap(message, context);
    });

    final initial = await _messaging.getInitialMessage();
    if (initial != null && context.mounted) {
      await Future.delayed(const Duration(milliseconds: 600));
      if (context.mounted) _handleMessageTap(initial, context);
    }
  }

  static Future<void> _saveToken() async {
    if (Platform.isIOS) {
      for (int i = 0; i < 15; i++) {
        final apns = await _messaging.getAPNSToken();
        if (apns != null) break;
        await Future.delayed(const Duration(seconds: 1));
      }
    }
    final token = await _messaging.getToken();
    if (token == null) return;
    await _updateToken(token);
  }

  static Future<void> _updateToken(String token) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    await _supabase
        .from('profiles')
        .update({'fcm_token': token})
        .eq('id', userId);
    debugPrint('>>> FCM token saved: $token');
  }

  static Future<void> clearToken() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    await _supabase
        .from('profiles')
        .update({'fcm_token': null})
        .eq('id', userId);
    await _messaging.deleteToken();
  }

  static void _handleMessageTap(RemoteMessage message, BuildContext context) {
    debugPrint('message ${message.data}');
    final conversationId = message.data['conversation_id'];
    if (conversationId == null || !context.mounted) return;

    // Go to /home and clear the stack, then push into the chat if we have
    // enough data — otherwise just land on inbox so the user can tap in.
    context.go('/home');

    final senderId = message.data['sender_id'];
    final senderName = message.data['sender_name']; // include in FCM payload
    if (senderId != null && senderName != null) {
      context.push(
        '/home/chat/$conversationId',
        extra: {'id': senderId, 'username': senderName},
      );
    }
  }

  static void _showInAppBanner(RemoteMessage message, BuildContext context) {
    final notification = message.notification;
    if (notification == null || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFF6C63FF),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  (notification.title ?? '?')[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title ?? '',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    notification.body ?? '',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFCCCCDD),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: const Color(0xFF1A1A2E),
        duration: const Duration(seconds: 4),
      ),
    );
  }
}
