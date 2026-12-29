import 'package:flutter/material.dart';

class WegavHomePage extends StatelessWidget {
  const WegavHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carenti — El Wegav')),
      body: const Center(child: Text('Bienvenue sur l’espace El Wegav')),
    );
  }
}