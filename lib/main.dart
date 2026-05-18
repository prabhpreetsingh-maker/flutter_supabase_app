import 'package:flutter/material.dart';
import 'package:flutter_supabase_app/Auth/authpage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://fkdhcwjagjkiaekwdtel.supabase.co',
    anonKey: 'sb_publishable_uNpxPX9ycKNBKNLUuq-_cw_bzr5UKYh',
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: AuthPage(),
    );
  }
}
