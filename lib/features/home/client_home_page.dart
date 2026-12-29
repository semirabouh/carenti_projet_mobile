import 'package:flutter/material.dart';

class ClientHomePage extends StatelessWidget {
  const ClientHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carenti — Client')),
      body: const Center(child: Text('Bienvenue sur l’espace Client')),
    );
  }
}