import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StartPage extends StatefulWidget {
  const StartPage({super.key});

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final SupabaseClient supabase = Supabase.instance.client;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _signInLoading = false;
  bool _googleSignInLoading = false;
  bool _signUpLoading = false;
  bool _obscurePassword = true;

  // Colors
  static const Color _primary = Color(0xFF6C63FF);
  static const Color _bg = Color(0xFFF7F8FC);
  static const Color _textPrimary = Color(0xFF1A1A2E);
  static const Color _textSecondary = Color(0xFF7B7B93);
  static const Color _fieldBg = Colors.white;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showSnack(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? Colors.redAccent : Colors.green,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: _textSecondary, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _fieldBg,
      contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      hintStyle: const TextStyle(color: _textSecondary, fontSize: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: _primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.2),
      ),
    );
  }

  Future<void> _signIn() async {
    final isValid = _formKey.currentState?.validate();

    if (isValid != true) return;

    FocusScope.of(context).unfocus();

    setState(() => _signInLoading = true);

    try {
      await supabase.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
    } catch (e) {
      final message = e is AuthException
          ? e.message
          : 'Failed to create account';
      _showSnack(message, isError: true);
    } finally {
      if (mounted) {
        setState(() => _signInLoading = false);
      }
    }
  }

  Future<void> _signUp() async {
    final isValid = _formKey.currentState?.validate();

    if (isValid != true) return;

    FocusScope.of(context).unfocus();

    setState(() => _signUpLoading = true);

    try {
      await supabase.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        emailRedirectTo: 'io.supabase.myflutterapp://login-callback',
      );

      _showSnack('Confirmation email sent successfully');
    } catch (e) {
      debugPrint(e.toString());

      _showSnack('Failed to create account', isError: true);
    } finally {
      if (mounted) {
        setState(() => _signUpLoading = false);
      }
    }
  }

  Future<void> _googleSignIn() async {
    setState(() => _googleSignInLoading = true);

    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? null
            : 'io.supabase.myflutterapp://login-callback/',
        authScreenLaunchMode: LaunchMode.inAppWebView,
      );
    } catch (e) {
      _showSnack('Google sign in failed', isError: true);
    } finally {
      if (mounted) {
        setState(() => _googleSignInLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Logo
                    Center(
                      child: Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          color: _primary.withValues(alpha:0.1),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Image.network(
                            'https://seeklogo.com/images/S/supabase-logo-DCC676FFE2-seeklogo.com.png',
                          ),
                        ),
                      ),
                    ),
        
                    const SizedBox(height: 28),
        
                    // Title
                    const Text(
                      'Welcome Back 👋',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                        letterSpacing: -0.6,
                      ),
                    ),
        
                    const SizedBox(height: 10),
        
                    const Text(
                      'Sign in to continue chatting securely.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _textSecondary,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
        
                    const SizedBox(height: 34),
        
                    // Email
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      style: const TextStyle(
                        fontSize: 15,
                        color: _textPrimary,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Email is required';
                        }
        
                        if (!value.contains('@')) {
                          return 'Enter valid email';
                        }
        
                        return null;
                      },
                      decoration: _inputDecoration(
                        hint: 'Email address',
                        icon: Icons.mail_outline_rounded,
                      ),
                    ),
        
                    const SizedBox(height: 16),
        
                    // Password
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      style: const TextStyle(
                        fontSize: 15,
                        color: _textPrimary,
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Password is required';
                        }
        
                        if (value.length < 6) {
                          return 'Minimum 6 characters';
                        }
        
                        return null;
                      },
                      decoration: _inputDecoration(
                        hint: 'Password',
                        icon: Icons.lock_outline_rounded,
                        suffixIcon: IconButton(
                          splashRadius: 18,
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            color: _textSecondary,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                      ),
                    ),
        
                    const SizedBox(height: 26),
        
                    // Sign In
                    SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _signInLoading ? null : _signIn,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: _signInLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Sign In',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
        
                    const SizedBox(height: 14),
        
                    // Sign Up
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        onPressed: _signUpLoading ? null : _signUp,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _primary,
                          side: BorderSide(color: _primary.withValues(alpha:0.25)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: _signUpLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Create Account',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
        
                    const SizedBox(height: 28),
        
                    Row(
                      children: [
                        Expanded(
                          child: Divider(
                            color: Colors.grey.withValues(alpha:0.25),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'OR',
                            style: TextStyle(
                              color: _textSecondary.withValues(alpha:0.8),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: Colors.grey.withValues(alpha:0.25),
                          ),
                        ),
                      ],
                    ),
        
                    const SizedBox(height: 28),
        
                    // Google
                    SizedBox(
                      height: 56,
                      child: OutlinedButton.icon(
                        onPressed: _googleSignInLoading
                            ? null
                            : _googleSignIn,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _textPrimary,
                          side: BorderSide(
                            color: Colors.grey.withValues(alpha:0.18),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        icon: _googleSignInLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Image.network(
                                'https://cdn.freebiesupply.com/logos/large/2x/google-icon-logo-png-transparent.png',
                                height: 20,
                              ),
                        label: Text(
                          _googleSignInLoading
                              ? 'Please wait...'
                              : 'Continue with Google',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
        
                    const SizedBox(height: 34),
        
                    const Center(
                      child: Text(
                        'Developed by Prabh',
                        style: TextStyle(
                          color: _textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
