import 'package:flutter/material.dart';
import 'package:flutter_supabase_app/Pages/inbox_page.dart';
import 'package:flutter_supabase_app/Pages/setup_profile_page.dart';
import 'package:flutter_supabase_app/Services/notification_service.dart';
import 'package:flutter_supabase_app/Services/presence_service.dart';
import 'package:flutter_supabase_app/pages/start_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final SupabaseClient supabase = Supabase.instance.client;

  User? _user;
  bool _hasProfile = false;
  bool _checkingProfile = true;
  bool _notificationInitialized = false;

  @override
  void initState() {
    super.initState();
    _getAuth();
  }

  Future<void> _checkProfile(String userId) async {
    try {
      final data = await supabase
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();

      setState(() {
        _hasProfile = data != null;
        _checkingProfile = false;
      });
    } catch (e) {
      setState(() {
        _hasProfile = false;
        _checkingProfile = false;
      });
    }
  }

  Future<void> _getAuth() async {
    final currentUser = supabase.auth.currentUser;
    setState(() => _user = currentUser);

    if (currentUser != null) {
      await _checkProfile(currentUser.id);
    } else {
      setState(() => _checkingProfile = false);
    }

    supabase.auth.onAuthStateChange.listen((event) async {
      final user = event.session?.user;

      if (event.event == AuthChangeEvent.signedOut) {
        _notificationInitialized = false;
        await NotificationService.clearToken();
        await PresenceService.leave();
      }

      setState(() {
        _user = user;
        _checkingProfile = user != null;
      });

      if (user != null) {
        await _checkProfile(user.id);
      }
    });
  }

  void _initNotificationsOnce() {
    if (_notificationInitialized) return;
    _notificationInitialized = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) NotificationService.initialize(context);
    });
    PresenceService.enter(); 
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingProfile) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_user == null) return StartPage();

    if (!_hasProfile) {
      return SetupProfilePage(
        onProfileCreated: () => setState(() => _hasProfile = true),
      );
    }

    _initNotificationsOnce();

    return const InboxPage();
  }
}
