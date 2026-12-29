import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/token_storage.dart';
import '../auth/login_page.dart';

class HomePage extends StatefulWidget {
  final String role;

  const HomePage({super.key, required this.role});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _apiClient = ApiClient();
  final _storage = TokenStorage();

  List<dynamic> _carnets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCarnets();
  }

  Future<void> _loadCarnets() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final response = await _apiClient.dio.get('/api/carnets/');
      final data = response.data;
      setState(() {
        _carnets = data is List ? data : (data['results'] as List? ?? []);
      });
    } catch (e) {
      setState(() => _error = 'Impossible de charger les carnets.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await _storage.clear();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Carenti (${widget.role})'),
        actions: [
          IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ListView.builder(
                  itemCount: _carnets.length,
                  itemBuilder: (_, index) {
                    final item = _carnets[index];
                    return ListTile(
                      title: Text(item.toString()),
                    );
                  },
                ),
    );
  }
}