import 'package:flutter/material.dart';
import 'package:flutter_supabase_app/Pages/inbox_page.dart';
import 'package:flutter_supabase_app/Pages/setup_profile_page.dart';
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
          .maybeSingle(); // ✅ returns null if not found, no error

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

    // Listen for future auth changes (login / logout / email confirm)
    supabase.auth.onAuthStateChange.listen((event) async {
      final user = event.session?.user;
      setState(() {
        _user = user;
        _checkingProfile = user != null;
      });

      if (user != null) {
        await _checkProfile(user.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Still checking — show a loader
    if (_checkingProfile) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // Not logged in
    if (_user == null) return const StartPage();

    // Logged in but no profile yet → ask for username
    if (!_hasProfile) {
      return SetupProfilePage(
        // Callback so AuthPage knows profile is done
        onProfileCreated: () {
          setState(() => _hasProfile = true);
        },
      );
    }

    // Logged in + profile exists → go to chat
    return const InboxPage();
  }
}
