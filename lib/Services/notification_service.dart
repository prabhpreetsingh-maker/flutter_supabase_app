// lib/Services/notification_service.dart
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('>>> Background message: ${message.messageId}');
}

class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final SupabaseClient _supabase = Supabase.instance.client;

  static Future<void> initialize(BuildContext context) async {
     debugPrint('🔥 NotificationService initialized');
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
      debugPrint('🔥 onMessageOpenedApp fired');
      debugPrint('🔥 data: ${message.data}');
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
    final conversationId = message.data['conversation_id'];
    if (conversationId == null || !context.mounted) return;
    debugPrint('Navigating to /home/chat/$conversationId');
    context.push('/home/chat/$conversationId');
  }
}
