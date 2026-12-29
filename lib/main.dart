import 'package:flutter/material.dart';
import 'features/auth/login_page.dart';

void main() {
  runApp(const CarentiApp());
}

class CarentiApp extends StatelessWidget {
  const CarentiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: const LoginPage(),
      routes: {
        '/login': (context) => const LoginPage(),
      },
    );
  }
}