import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/token_storage.dart';

class BoutiquierHomePage extends StatefulWidget {
  final String apiBaseUrl;
  final String token;
  final VoidCallback? onLogout;
  final String loginRouteName;

  const BoutiquierHomePage({
    super.key,
    this.apiBaseUrl = 'http://127.0.0.1:8000/api',
    this.token = '',
    this.onLogout,
    this.loginRouteName = '/login',
  });

  @override
  State<BoutiquierHomePage> createState() => _BoutiquierHomePageState();
}

class _BoutiquierHomePageState extends State<BoutiquierHomePage>
    with SingleTickerProviderStateMixin {
  static const _primaryGreen = Color(0xFF006233);
  static const _accentGold = Color(0xFFFFC400);
  static const _bgLight = Color(0xFFF4F6F5);

  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final TokenStorage _storage = TokenStorage();

  bool _loading = true;
  bool _loggingOut = false;
  String? _error;
  String _searchQuery = '';
  int _activeTab = 0;

  Map<String, dynamic> _stats = {
    'nb_clients': 0,
    'nb_carnets': 0,
    'nb_wegavs': 0,
    'total_dettes': 0.0,
  };
  List<dynamic> _clients = [];
  List<dynamic> _carnets = [];
  List<dynamic> _wegavs = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index != _activeTab) {
        setState(() => _activeTab = _tabController.index);
      }
    });
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.trim().toLowerCase());
    });
    _fetchDashboard();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<String> _resolveToken() async {
    if (widget.token.trim().isNotEmpty) {
      return widget.token.trim();
    }
    try {
      final dynamic s = _storage;
      final res = await s.getToken();
      return (res ?? '').toString().trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _clearStoredSession() async {
    final dynamic s = _storage;
    final attempts = <Future<dynamic> Function()>[
      () => s.clearSession(),
      () => s.clear(),
      () => s.deleteToken(),
      () => s.clearTokens(),
    ];

    for (final call in attempts) {
      try {
        await call();
        return;
      } on NoSuchMethodError {
        continue;
      } catch (_) {
        // Si la méthode existe mais a levé une erreur, on continue quand même la déconnexion
      }
    }
  }

  Future<void> _fetchDashboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final base = widget.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/boutiquier/dashboard/');
    final token = await _resolveToken();

    try {
      final headers = <String, String>{'Accept': 'application/json'};
      if (token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (!mounted) return;
        setState(() {
          _stats = Map<String, dynamic>.from(decoded['stats'] as Map? ?? {});
          _clients = (decoded['clients'] as List? ?? []);
          _carnets = (decoded['carnets'] as List? ?? []);
          _wegavs = (decoded['wegavs'] as List? ?? []);
          _loading = false;
        });
      } else {
        String detail = 'Erreur ${response.statusCode}';
        try {
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          detail = body['detail']?.toString() ?? detail;
        } catch (_) {}
        if (!mounted) return;
        setState(() {
          _error = detail;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Connexion impossible : $e';
        _loading = false;
      });
    }
  }

  void _openTab(int index) {
    setState(() => _activeTab = index);
    _tabController.animateTo(index);
  }

  Future<void> _handleLogout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);

    await _clearStoredSession();

    if (!mounted) return;

    if (widget.onLogout != null) {
      widget.onLogout!();
      setState(() => _loggingOut = false);
      return;
    }

    final nav = Navigator.of(context, rootNavigator: true);
    try {
      await nav.pushNamedAndRemoveUntil(widget.loginRouteName, (route) => false);
    } catch (_) {
      nav.popUntil((route) => route.isFirst);
    } finally {
      if (mounted) {
        setState(() => _loggingOut = false);
      }
    }
  }

  bool _matchesQuery(dynamic rawItem, List<String> keys) {
    if (_searchQuery.isEmpty) return true;
    if (rawItem is! Map) return false;
    return keys.any(
      (k) => (rawItem[k]?.toString().toLowerCase() ?? '').contains(_searchQuery),
    );
  }

  String _formatAmount(dynamic val) {
    final numValue = (val is num) ? val.toDouble() : double.tryParse('$val') ?? 0.0;
    return '${numValue.toStringAsFixed(0)} MRU';
  }

  @override
  Widget build(BuildContext context) {
    final filteredClients = _clients
        .where((c) => _matchesQuery(c, ['nom', 'prenom', 'telephone', 'id_carnet']))
        .toList();
    final filteredCarnets = _carnets
        .where((c) => _matchesQuery(c, ['client_nom', 'telephone', 'id_carnet']))
        .toList();
    final filteredWegavs = _wegavs
        .where((w) => _matchesQuery(w, ['nom', 'prenom', 'telephone']))
        .toList();

    return Scaffold(
      backgroundColor: _bgLight,
      appBar: AppBar(
        backgroundColor: _primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.storefront_rounded, color: _accentGold, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              'Carenti — Boutiquier',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _fetchDashboard,
            icon: const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _loggingOut ? null : _handleLogout,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: _loggingOut
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Déconnexion'),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: _accentGold,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(icon: const Icon(Icons.people_alt_rounded, size: 18), text: 'Clients (${_clients.length})'),
            Tab(icon: const Icon(Icons.menu_book_rounded, size: 18), text: 'Carnets (${_carnets.length})'),
            Tab(icon: const Icon(Icons.support_agent_rounded, size: 18), text: 'Wegav (${_wegavs.length})'),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            children: [
              _buildKpiRow(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  elevation: 1,
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Rechercher (nom, téléphone, N° carnet)...',
                      prefixIcon: const Icon(Icons.search_rounded, color: _primaryGreen),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: _searchController.clear,
                            ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _buildBody(filteredClients, filteredCarnets, filteredWegavs),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiRow() {
    Widget kpiCard({
      required int? targetTab,
      required String label,
      required String value,
      required IconData icon,
      required Color accent,
    }) {
      final isSelected = targetTab != null && _activeTab == targetTab;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: targetTab == null ? null : () => _openTab(targetTab),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? _primaryGreen : Colors.transparent,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: accent),
                ),
                const SizedBox(height: 8),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 2),
      child: Row(
        children: [
          kpiCard(
            targetTab: 0,
            label: 'Clients',
            value: '${_stats['nb_clients'] ?? 0}',
            icon: Icons.people_alt_rounded,
            accent: _primaryGreen,
          ),
          kpiCard(
            targetTab: 1,
            label: 'Carnets',
            value: '${_stats['nb_carnets'] ?? 0}',
            icon: Icons.menu_book_rounded,
            accent: const Color(0xFF1E6091),
          ),
          kpiCard(
            targetTab: 2,
            label: 'Wegav',
            value: '${_stats['nb_wegavs'] ?? 0}',
            icon: Icons.support_agent_rounded,
            accent: const Color(0xFFB45309),
          ),
          kpiCard(
            targetTab: 1,
            label: 'Dettes',
            value: _formatAmount(_stats['total_dettes']),
            icon: Icons.account_balance_wallet_rounded,
            accent: const Color(0xFFB91C1C),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    List<dynamic> clients,
    List<dynamic> carnets,
    List<dynamic> wegavs,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _primaryGreen));
    }
    if (_error != null) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 40, color: Colors.red.shade600),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _fetchDashboard,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryGreen,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    return TabBarView(
      controller: _tabController,
      children: [
        _buildClientsList(clients),
        _buildCarnetsList(carnets),
        _buildWegavsList(wegavs),
      ],
    );
  }

  Widget _buildClientsList(List<dynamic> items) {
    if (items.isEmpty) return const Center(child: Text('Aucun client trouvé.'));
    return RefreshIndicator(
      color: _primaryGreen,
      onRefresh: _fetchDashboard,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final c = items[i] as Map;
          final fullName = '${c['prenom'] ?? ''} ${c['nom'] ?? ''}'.trim();
          final hasCarnet = c['id_carnet'] != null;
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: CircleAvatar(
                backgroundColor: _primaryGreen.withValues(alpha: 0.12),
                child: const Icon(Icons.person_rounded, color: _primaryGreen),
              ),
              title: Text(
                fullName.isEmpty ? 'Client #${c['id_utilisateur']}' : fullName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Tél: ${c['telephone'] ?? '-'}  •  ${hasCarnet ? 'Carnet #${c['id_carnet']}' : 'Sans carnet'}',
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatAmount(c['solde_credit']),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: _primaryGreen),
                  ),
                  Text(
                    'Plafond: ${_formatAmount(c['plafond_credit'])}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCarnetsList(List<dynamic> items) {
    if (items.isEmpty) return const Center(child: Text('Aucun carnet trouvé.'));
    return RefreshIndicator(
      color: _primaryGreen,
      onRefresh: _fetchDashboard,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final c = items[i] as Map;
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: CircleAvatar(
                backgroundColor: const Color(0xFF1E6091).withValues(alpha: 0.12),
                child: const Icon(Icons.menu_book_rounded, color: Color(0xFF1E6091)),
              ),
              title: Text(
                'Carnet #${c['id_carnet']} — ${c['client_nom'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Tél: ${c['telephone'] ?? '-'}'),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatAmount(c['solde_credit']),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)),
                  ),
                  Text(
                    'Plafond: ${_formatAmount(c['plafond_credit'])}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildWegavsList(List<dynamic> items) {
    if (items.isEmpty) return const Center(child: Text('Aucun Wegav trouvé.'));
    return RefreshIndicator(
      color: _primaryGreen,
      onRefresh: _fetchDashboard,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final w = items[i] as Map;
          final fullName = '${w['prenom'] ?? ''} ${w['nom'] ?? ''}'.trim();
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: CircleAvatar(
                backgroundColor: const Color(0xFFB45309).withValues(alpha: 0.12),
                child: const Icon(Icons.support_agent_rounded, color: Color(0xFFB45309)),
              ),
              title: Text(
                fullName.isEmpty ? 'Wegav #${w['id_utilisateur']}' : fullName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Tél: ${w['telephone'] ?? '-'}'),
            ),
          );
        },
      ),
    );
  }
}