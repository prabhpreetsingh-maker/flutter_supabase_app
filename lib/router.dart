// lib/router.dart
import 'package:flutter_supabase_app/Auth/authpage.dart';
import 'package:flutter_supabase_app/Pages/inbox_page.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'pages/chat_page.dart';

final goRouter = GoRouter(
  initialLocation: '/home',
  redirect: (context, state) {
    final session = Supabase.instance.client.auth.currentSession;
    final isAuth = session != null;
    final isOnAuth = state.matchedLocation == '/auth';

    if (!isAuth && !isOnAuth) return '/auth';
    if (isAuth && isOnAuth) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/auth', builder: (context, state) => const AuthPage()),
    GoRoute(
      path: '/home',
      builder: (context, state) => const InboxPage(), // wraps InboxPage
      routes: [
        GoRoute(
          path: 'chat/:conversationId',
          builder: (context, state) {
            final conversationId = state.pathParameters['conversationId']!;
            // otherUser is passed as extra — a Map<String, dynamic>
            final otherUser = state.extra as Map<String, dynamic>? ?? {};
            return ChatPage(
              conversationId: conversationId,
              otherUser: otherUser,
            );
          },
        ),
      ],
    ),
  ],
);
