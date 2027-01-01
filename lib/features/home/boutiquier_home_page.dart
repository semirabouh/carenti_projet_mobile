import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/token_storage.dart';

typedef JsonMap = Map<String, dynamic>;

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
  bool _creatingWegav = false;
  String? _error;
  String _searchQuery = '';
  int _activeTab = 0;

  JsonMap _stats = {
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

  Future<dynamic> _authHeaders({bool jsonBody = false}) async {
    final token = await _resolveToken();
    return {
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  String _apiUrl(String path) {
    final base = widget.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base${path.startsWith('/') ? path : '/$path'}';
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB91C1C) : _primaryGreen,
      ),
    );
  }

  String _extraireMessageErreur(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        final msg = decoded['message'] ?? decoded['detail'] ?? decoded['error'];
        if (msg != null && msg.toString().trim().isNotEmpty) {
          return msg.toString().trim();
        }
      }
    } catch (_) {}
    return 'Erreur ${res.statusCode}';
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
      } catch (_) {}
    }
  }

  Future<void> _fetchDashboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final uri = Uri.parse(_apiUrl('/boutiquier/dashboard/'));

    try {
      final response = await http.get(uri, headers: await _authHeaders());

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as JsonMap;
        if (!mounted) return;
        setState(() {
          _stats = JsonMap.from(decoded['stats'] as Map? ?? {});
          _clients = (decoded['clients'] as List? ?? []);
          _carnets = (decoded['carnets'] as List? ?? []);
          _wegavs = (decoded['wegavs'] as List? ?? []);
          _loading = false;
        });
      } else {
        String detail = 'Erreur ${response.statusCode}';
        try {
          final body = jsonDecode(response.body) as JsonMap;
          detail = (body['message'] ?? body['detail'] ?? body['error'])?.toString() ?? detail;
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

  Future<void> _creerWegav() async {
    if (_creatingWegav) return;

    final prenomCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    final mdpCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.person_add_alt_1_rounded, color: _primaryGreen),
            SizedBox(width: 8),
            Text('Nouveau Wegav'),
          ],
        ),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: prenomCtrl,
                  decoration: const InputDecoration(labelText: 'Prénom'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: nomCtrl,
                  decoration: const InputDecoration(labelText: 'Nom'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: telCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Téléphone'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: mdpCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Mot de passe'),
                  validator: (v) => (v == null || v.length < 6) ? 'Min. 4 caractères' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton.icon(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(ctx, true);
              }
            },
            style: FilledButton.styleFrom(backgroundColor: _primaryGreen),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Créer'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    setState(() => _creatingWegav = true);
    try {
      final headers = Map<String, String>.from(await _authHeaders(jsonBody: true));
      final res = await http.post(
        Uri.parse(_apiUrl('/boutiquier/wegavs/')),
        headers: headers,
        body: jsonEncode({
          'prenom': prenomCtrl.text.trim(),
          'nom': nomCtrl.text.trim(),
          'telephone': telCtrl.text.trim(),
          'mot_de_passe': mdpCtrl.text,
        }),
      );

      if (res.statusCode == 201) {
        _showSnack('Compte Wegav créé.');
        await _fetchDashboard();
      } else {
        _showSnack(_extraireMessageErreur(res), isError: true);
      }
    } catch (e) {
      _showSnack('Connexion impossible : $e', isError: true);
    } finally {
      if (mounted) setState(() => _creatingWegav = false);
    }
  }

  Future<void> _modifierPlafondCarnet(Map carnet) async {
    final idCarnet = carnet['id_carnet'];
    if (idCarnet == null) return;

    final actuel = carnet['plafond_credit'] ?? 0;
    final ctrl = TextEditingController(text: '$actuel');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.speed_rounded, color: _primaryGreen),
            const SizedBox(width: 8),
            Text('Plafond — Carnet #$idCarnet'),
          ],
        ),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Nouveau plafond (MRU)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _primaryGreen),
            icon: const Icon(Icons.save_rounded, size: 18),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    final nouveau = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
    if (nouveau == null || nouveau < 0) {
      _showSnack('Plafond invalide.', isError: true);
      return;
    }

    final headers = await _authHeaders(jsonBody: true);
    final res = await http.patch(
      Uri.parse(_apiUrl('/carnets/$idCarnet/plafond/')),
      headers: headers,
      body: jsonEncode({'nouveau_plafond': nouveau}),
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      _showSnack('Plafond mis à jour.');
      await _fetchDashboard();
    } else {
      _showSnack(_extraireMessageErreur(res), isError: true);
    }
  }

  Future<void> _supprimerWegav(Map wegav) async {
    final id = wegav['id_utilisateur'];
    if (id == null) return;

    final nomComplet = '${wegav['prenom'] ?? ''} ${wegav['nom'] ?? ''}'.trim();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Supprimer le Wegav'),
        content: Text(
          'Supprimer le compte ${nomComplet.isEmpty ? '#$id' : nomComplet} ?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final headers = Map<String, String>.from(await _authHeaders());
      final res = await http.delete(
        Uri.parse(_apiUrl('/boutiquier/wegavs/$id/')),
        headers: headers,
      );

      if (res.statusCode == 204 || (res.statusCode >= 200 && res.statusCode < 300)) {
        _showSnack('Wegav supprimé.');
        await _fetchDashboard();
      } else {
        _showSnack(_extraireMessageErreur(res), isError: true);
      }
    } catch (e) {
      _showSnack('Connexion impossible : $e', isError: true);
    }
  }

  Future<void> _openCarnetDetailPage(Map carnet) async {
    final headers = await _authHeaders(jsonBody: true);
    if (!mounted) return;

    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CarnetDetailPage(
          apiBaseUrl: widget.apiBaseUrl,
          carnet: JsonMap.from(carnet),
          headers: headers,
          primaryGreen: _primaryGreen,
          accentGold: _accentGold,
          bgLight: _bgLight,
        ),
      ),
    );

    if (changed == true) {
      await _fetchDashboard();
    }
  }

  Future<void> _ouvrirJournalAuditWegav() async {
    final headers = Map<String, String>.from(await _authHeaders());
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WegavAuditPage(
          apiBaseUrl: widget.apiBaseUrl,
          headers: headers,
          primaryGreen: _primaryGreen,
          accentGold: _accentGold,
          bgLight: _bgLight,
        ),
      ),
    );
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
      if (mounted) setState(() => _loggingOut = false);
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
      floatingActionButton: _activeTab == 2
          ? FloatingActionButton.extended(
              onPressed: _creatingWegav ? null : _creerWegav,
              backgroundColor: _primaryGreen,
              foregroundColor: Colors.white,
              icon: _creatingWegav
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.person_add_alt_1_rounded),
              label: Text(_creatingWegav ? 'Création...' : 'Nouveau Wegav'),
            )
          : null,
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
            tooltip: 'Journal El Wegav',
            onPressed: _ouvrirJournalAuditWegav,
            icon: const Icon(Icons.fact_check_rounded),
          ),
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
          kpiCard(targetTab: 0, label: 'Clients', value: '${_stats['nb_clients'] ?? 0}', icon: Icons.people_alt_rounded, accent: _primaryGreen),
          kpiCard(targetTab: 1, label: 'Carnets', value: '${_stats['nb_carnets'] ?? 0}', icon: Icons.menu_book_rounded, accent: const Color(0xFF1E6091)),
          kpiCard(targetTab: 2, label: 'Wegav', value: '${_stats['nb_wegavs'] ?? 0}', icon: Icons.support_agent_rounded, accent: const Color(0xFFB45309)),
          kpiCard(targetTab: 1, label: 'Dettes', value: _formatAmount(_stats['total_dettes']), icon: Icons.account_balance_wallet_rounded, accent: const Color(0xFFB91C1C)),
        ],
      ),
    );
  }

  Widget _buildBody(List<dynamic> clients, List<dynamic> carnets, List<dynamic> wegavs) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: _primaryGreen));
    if (_error != null) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 40, color: Colors.red.shade600),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _fetchDashboard,
                style: ElevatedButton.styleFrom(backgroundColor: _primaryGreen, foregroundColor: Colors.white),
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
              title: Text(fullName.isEmpty ? 'Client #${c['id_utilisateur']}' : fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Tél: ${c['telephone'] ?? '-'}  •  ${hasCarnet ? 'Carnet #${c['id_carnet']}' : 'Sans carnet'}'),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_formatAmount(c['solde_credit']), style: const TextStyle(fontWeight: FontWeight.w800, color: _primaryGreen)),
                  Text('Plafond: ${_formatAmount(c['plafond_credit'])}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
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
              onTap: () => _openCarnetDetailPage(c),
              leading: CircleAvatar(
                backgroundColor: const Color(0xFF1E6091).withValues(alpha: 0.12),
                child: const Icon(Icons.menu_book_rounded, color: Color(0xFF1E6091)),
              ),
              title: Text('Carnet #${c['id_carnet']} — ${c['client_nom'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Tél: ${c['telephone'] ?? '-'}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_formatAmount(c['solde_credit']), style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB91C1C))),
                      Text('Plafond: ${_formatAmount(c['plafond_credit'])}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Modifier le plafond',
                    icon: const Icon(Icons.speed_rounded, color: _primaryGreen),
                    onPressed: () => _modifierPlafondCarnet(c),
                  ),
                  const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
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
        padding: const EdgeInsets.only(bottom: 84),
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
              title: Text(fullName.isEmpty ? 'Wegav #${w['id_utilisateur']}' : fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Tél: ${w['telephone'] ?? '-'}'),
              trailing: IconButton(
                tooltip: 'Supprimer ce Wegav',
                icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB91C1C)),
                onPressed: () => _supprimerWegav(w),
              ),
            ),
          );
        },
      ),
    );
  }
}

class CarnetDetailPage extends StatefulWidget {
  final String apiBaseUrl;
  final JsonMap carnet;
  final Map<String, String> headers;
  final Color primaryGreen;
  final Color accentGold;
  final Color bgLight;

  const CarnetDetailPage({
    super.key,
    required this.apiBaseUrl,
    required this.carnet,
    required this.headers,
    required this.primaryGreen,
    required this.accentGold,
    required this.bgLight,
  });

  @override
  State<CarnetDetailPage> createState() => _CarnetDetailPageState();
}

class _CarnetDetailPageState extends State<CarnetDetailPage> {
  bool _loading = true;
  bool _hasChanges = false;
  List<JsonMap> _credits = [];
  List<JsonMap> _paiements = [];
  Map<String, double> _totauxArticles = {};
  double _solde = 0;
  double _plafond = 0;

  @override
  void initState() {
    super.initState();
    _solde = (widget.carnet['solde_credit'] is num)
        ? (widget.carnet['solde_credit'] as num).toDouble()
        : double.tryParse('${widget.carnet['solde_credit']}') ?? 0.0;
    _plafond = (widget.carnet['plafond_credit'] is num)
        ? (widget.carnet['plafond_credit'] as num).toDouble()
        : double.tryParse('${widget.carnet['plafond_credit']}') ?? 0.0;
    _chargerDetails();
  }

  String _url(String path) {
    final base = widget.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base${path.startsWith('/') ? path : '/$path'}';
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: isError ? const Color(0xFFB91C1C) : widget.primaryGreen),
    );
  }

  String _extraireMessageErreur(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        final msg = decoded['message'] ?? decoded['detail'] ?? decoded['error'];
        if (msg != null && msg.toString().trim().isNotEmpty) {
          return msg.toString().trim();
        }
      }
    } catch (_) {}
    return 'Erreur ${res.statusCode}';
  }

  Future<void> _chargerDetails() async {
    final idCarnet = widget.carnet['id_carnet'];
    setState(() => _loading = true);

    try {
      final uri = Uri.parse(_url('/carnets/$idCarnet/'));
      final res = await http.get(uri, headers: widget.headers);
      debugPrint('GET ${res.request?.url} -> ${res.statusCode}');

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map;
        final rawCredits = (decoded['credits'] is List) ? decoded['credits'] as List : const [];
        final credits = rawCredits
            .whereType()
            .map((e) => JsonMap.from(e))
            .toList();

        final rawPaiements = (decoded['paiements'] is List)
            ? decoded['paiements'] as List
            : (decoded['historique_paiements'] is List)
                ? decoded['historique_paiements'] as List
                : (decoded['payments'] is List)
                    ? decoded['payments'] as List
                    : const [];
        final paiements = rawPaiements
            .whereType()
            .map((e) => JsonMap.from(e))
            .toList();

        debugPrint('PAIEMENTS_PARSED=${paiements.length}');

        final totaux = <String, double>{};
        for (final cr in credits) {
          final lignes = (cr['lignes'] is List) ? cr['lignes'] as List : const [];
          for (final l in lignes) {
            if (l is! Map) continue;
            final nom = (l['nom'] ?? l['article_nom'] ?? 'Article').toString().trim();
            final qte = (l['quantite'] is num)
                ? (l['quantite'] as num).toDouble()
                : double.tryParse('${l['quantite']}') ?? 1.0;
            totaux[nom] = (totaux[nom] ?? 0) + qte;
          }
        }

        if (!mounted) return;
        setState(() {
          _credits = credits;
          _paiements = paiements;
          _totauxArticles = totaux;
          _solde = (decoded['solde_credit'] is num)
              ? (decoded['solde_credit'] as num).toDouble()
              : _solde;
          _plafond = (decoded['plafond_credit'] is num)
              ? (decoded['plafond_credit'] as num).toDouble()
              : _plafond;
          _loading = false;
        });
        return;
      } else {
        _snack(_extraireMessageErreur(res), isError: true);
      }
    } catch (e) {
      debugPrint('ERR_CHARGER_DETAILS: $e');
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

  List<JsonMap> _parserLignesCredit(String saisie) {
    final parties = saisie.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final lignes = <JsonMap>[];

    for (final item in parties) {
      final tokens = item.split(RegExp(r'\s+'));
      if (tokens.length < 2) continue;
      final prix = double.tryParse(tokens.last.replaceAll(',', '.'));
      if (prix == null || prix < 0) continue;

      double quantite = 1.0;
      String nom;
      if (tokens.length >= 3) {
        final premier = double.tryParse(tokens.first.replaceAll(',', '.'));
        if (premier != null && premier > 0) {
          quantite = premier;
          nom = tokens.sublist(1, tokens.length - 1).join(' ');
        } else {
          nom = tokens.sublist(0, tokens.length - 1).join(' ');
        }
      } else {
        nom = tokens.first;
      }
      nom = nom.trim();
      if (nom.isEmpty) continue;
      lignes.add({'nom': nom, 'quantite': quantite, 'prix': prix});
    }
    return lignes;
  }

  Future<void> _ajouterCredit() async {
    final idCarnet = widget.carnet['id_carnet'];
    final idClient = widget.carnet['id_utilisateur'];
    final articlesCtrl = TextEditingController();
    final montantCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final lignes = _parserLignesCredit(articlesCtrl.text);
          final total = lignes.fold<double>(
            0,
            (s, l) => s + (l['quantite'] as double) * (l['prix'] as double),
          );

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.post_add_rounded, color: Color(0xFF006233)),
                SizedBox(width: 8),
                Text('Nouveau crédit'),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: articlesCtrl,
                    maxLines: 2,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(labelText: 'Articles (ex: 30 stylo, 20 riz, 10 eau)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: montantCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: lignes.isNotEmpty
                          ? 'Total auto: ${total.toStringAsFixed(0)} MRU'
                          : 'Montant (MRU)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(backgroundColor: widget.primaryGreen),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Ajouter'),
              ),
            ],
          );
        },
      ),
    );

    if (ok != true) return;
    final lignes = _parserLignesCredit(articlesCtrl.text);
    final manuel = double.tryParse(montantCtrl.text.trim().replaceAll(',', '.'));
    final montant = lignes.isNotEmpty
        ? (manuel != null && manuel > 0
            ? manuel
            : lignes.fold<double>(0, (s, l) => s + (l['quantite'] as double) * (l['prix'] as double)))
        : manuel;

    if (montant == null || montant <= 0 || idClient == null) {
      _snack('Montant ou client invalide.', isError: true);
      return;
    }

    final res = await http.post(
      Uri.parse(_url('/carnets/$idCarnet/credits/')),
      headers: widget.headers,
      body: jsonEncode({
        'id_client': idClient,
        'montant': montant,
        'lignes': lignes,
        'mettre_a_jour_catalogue': true,
      }),
    );

    if (res.statusCode == 201) {
      _hasChanges = true;
      _snack('Crédit ajouté.');
      await _chargerDetails();
    } else {
      _snack(_extraireMessageErreur(res), isError: true);
    }
  }

  Future<void> _ajouterPaiement() async {
    final idCarnet = widget.carnet['id_carnet'];
    final idClient = widget.carnet['id_utilisateur'];
    final montantCtrl = TextEditingController();

    int? selectedCreditId;
    if (_credits.isNotEmpty) {
      final rawId = _credits.first['id_credit'] ?? _credits.first['id'];
      selectedCreditId = rawId is int ? rawId : int.tryParse('$rawId');
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.payments_rounded, color: widget.primaryGreen),
              const SizedBox(width: 8),
              const Text('Ajouter un paiement'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_credits.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: selectedCreditId,
                  decoration: const InputDecoration(labelText: 'Crédit concerné'),
                  items: _credits.map((cr) {
                    final rawId = cr['id_credit'] ?? cr['id'];
                    final cid = rawId is int ? rawId : int.tryParse('$rawId');
                    return DropdownMenuItem<int>(
                      value: cid,
                      child: Text('Crédit #$cid — ${cr['montant'] ?? 0} MRU'),
                    );
                  }).toList(),
                  onChanged: (v) => setDialogState(() => selectedCreditId = v),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: montantCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Montant payé (MRU)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: widget.primaryGreen),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Valider'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    final montant = double.tryParse(montantCtrl.text.trim().replaceAll(',', '.'));
    if (montant == null || idClient == null) {
      _snack('Montant ou client invalide.', isError: true);
      return;
    }
    if (selectedCreditId == null) {
      _snack('Aucun crédit sélectionné pour ce paiement.', isError: true);
      return;
    }

    final res = await http.post(
      Uri.parse(_url('/carnets/$idCarnet/paiements/')),
      headers: widget.headers,
      body: jsonEncode({
        'id_client': idClient,
        'id_credit': selectedCreditId,
        'montant': montant,
      }),
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      _hasChanges = true;
      _snack('Paiement enregistré.');
      await _chargerDetails();
    } else {
      _snack(_extraireMessageErreur(res), isError: true);
    }
  }

  Future<void> _supprimerPaiement(JsonMap paiement) async {
    final idCarnet = widget.carnet['id_carnet'];
    final idPaiement = paiement['id_paiement'] ?? paiement['id'];
    if (idPaiement == null) {
      _snack('Identifiant de paiement manquant côté API.', isError: true);
      return;
    }

    final res = await http.delete(
      Uri.parse(_url('/carnets/$idCarnet/paiements/$idPaiement/')),
      headers: widget.headers,
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      _hasChanges = true;
      _snack('Paiement supprimé.');
      await _chargerDetails();
    } else {
      _snack(_extraireMessageErreur(res), isError: true);
    }
  }

  Future<void> _supprimerCarnet() async {
    final idCarnet = widget.carnet['id_carnet'];
    if (idCarnet == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Effacer le carnet'),
        content: Text('Voulez-vous effacer le carnet #$idCarnet ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            child: const Text('Effacer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final res = await http.delete(
      Uri.parse(_url('/carnets/$idCarnet/')),
      headers: widget.headers,
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (!mounted) return;
      _snack('Carnet effacé.');
      Navigator.of(context).pop(true);
    } else {
      _snack(_extraireMessageErreur(res), isError: true);
    }
  }

  Future<void> _modifierCredit(JsonMap credit) async {
    final idCarnet = widget.carnet['id_carnet'];
    final idCredit = credit['id_credit'] ?? credit['id'];
    if (idCredit == null) {
      _snack('Identifiant de crédit manquant côté API.', isError: true);
      return;
    }

    final actuel = credit['montant'] ?? 0;
    final ctrl = TextEditingController(text: '$actuel');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.tune_rounded, color: Color(0xFF1E6091)),
            SizedBox(width: 8),
            Text('Modifier le crédit'),
          ],
        ),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Nouveau montant (MRU)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1E6091)),
            icon: const Icon(Icons.save_rounded, size: 18),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    final nouveau = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
    if (nouveau == null || nouveau <= 0) {
      _snack('Montant invalide.', isError: true);
      return;
    }

    final res = await http.patch(
      Uri.parse(_url('/carnets/$idCarnet/credits/$idCredit/')),
      headers: widget.headers,
      body: jsonEncode({'nouveau_montant': nouveau}),
    );

    if (res.statusCode == 200) {
      _hasChanges = true;
      _snack('Crédit mis à jour.');
      await _chargerDetails();
    } else {
      _snack(_extraireMessageErreur(res), isError: true);
    }
  }

  Future<void> _voirEtatADate() async {
    final idCarnet = widget.carnet['id_carnet'];
    if (idCarnet == null) return;

    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2023, 1, 1),
      lastDate: now,
      helpText: 'Choisir une date de référence',
      builder: (ctx, child) {
        final base = Theme.of(ctx);
        return Theme(
          data: base.copyWith(
            colorScheme: base.colorScheme.copyWith(
              primary: widget.primaryGreen,
              onPrimary: Colors.white,
              secondary: widget.accentGold,
              surface: Colors.white,
              onSurface: const Color(0xFF1F2937),
            ),
            datePickerTheme: DatePickerThemeData(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              headerBackgroundColor: widget.primaryGreen,
              headerForegroundColor: Colors.white,
              todayBorder: BorderSide(color: widget.accentGold, width: 1.5),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null) return;

    final dateStr =
        '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';

    final uri = Uri.parse(_url('/carnets/$idCarnet/etat/'))
        .replace(queryParameters: {'date': dateStr});

    try {
      final res = await http.get(uri, headers: widget.headers);
      if (res.statusCode != 200) {
        _snack(_extraireMessageErreur(res), isError: true);
        return;
      }
      final decoded = jsonDecode(res.body) as Map;
      if (!mounted) return;

      final cumul = decoded['cumul_credits_date'] ?? decoded['total_credits'] ?? '-';
      final taux = decoded['taux_utilisation_actuel'];
      final solde = decoded['solde'];

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.history_rounded, color: widget.primaryGreen),
              const SizedBox(width: 8),
              Text('État au $dateStr'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cumul crédits : $cumul MRU'),
              if (solde != null) Text('Solde : $solde MRU'),
              if (taux != null) Text('Taux utilisation actuel : $taux%'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    } catch (e) {
      _snack('Connexion impossible : $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nom = (widget.carnet['client_nom'] ?? 'Client').toString();
    final idCarnet = widget.carnet['id_carnet'];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_hasChanges);
      },
      child: Scaffold(
        backgroundColor: widget.bgLight,
        appBar: AppBar(
          backgroundColor: widget.primaryGreen,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.of(context).pop(_hasChanges),
          ),
          title: Text('Carnet #$idCarnet — $nom'),
          actions: [
            IconButton(
              tooltip: 'État à une date',
              icon: const Icon(Icons.calendar_month_rounded),
              onPressed: _voirEtatADate,
            ),
            IconButton(
              tooltip: 'Effacer le carnet',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _supprimerCarnet,
            ),
          ],
        ),
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FloatingActionButton.extended(
              heroTag: 'btn_paiement',
              onPressed: _ajouterPaiement,
              backgroundColor: const Color(0xFF1E6091),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.payments_rounded),
              label: const Text('Paiement'),
            ),
            const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'btn_credit',
              onPressed: _ajouterCredit,
              backgroundColor: widget.primaryGreen,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.post_add_rounded),
              label: const Text('Ajouter un crédit'),
            ),
          ],
        ),
        body: _loading
            ? Center(child: CircularProgressIndicator(color: widget.primaryGreen))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Dette totale', style: TextStyle(color: Colors.grey)),
                              Text(
                                '${_solde.toStringAsFixed(0)} MRU',
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)),
                              ),
                              Text(
                                'Plafond: ${_plafond.toStringAsFixed(0)} MRU',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                          Text('Tél: ${widget.carnet['telephone'] ?? '-'}'),
                        ],
                      ),
                    ),
                  ),
                  if (_totauxArticles.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text('Détail des articles dus', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _totauxArticles.entries
                          .map((e) => Chip(
                                avatar: const Icon(Icons.inventory_2_outlined, size: 16),
                                label: Text('${e.value.toStringAsFixed(0)} ${e.key}'),
                              ))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('Crédits enregistrés', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 8),
                  if (_credits.isEmpty)
                    const Card(
                      elevation: 0,
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Aucun détail de crédit retourné par l\'API pour ce carnet. Utilise le bouton "Ajouter un crédit" ci-dessous.',
                        ),
                      ),
                    )
                  else
                    ..._credits.map((cr) {
                      final lignes = ((cr['lignes'] as List?) ?? [])
                          .map((l) => '${(l as Map)['quantite'] ?? ''} ${(l['nom'] ?? l['article_nom'] ?? '')}'.trim())
                          .where((s) => s.isNotEmpty)
                          .join(', ');
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          title: Text('${cr['montant'] ?? 0} MRU', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(lignes.isEmpty ? (cr['date_creation'] ?? '').toString() : lignes),
                          trailing: IconButton(
                            tooltip: 'Modifier ce crédit',
                            icon: const Icon(Icons.tune_rounded, color: Color(0xFF1E6091)),
                            onPressed: () => _modifierCredit(cr),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 16),
                  const Text('Paiements enregistrés', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 8),
                  if (_paiements.isEmpty)
                    const Card(
                      elevation: 0,
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Aucun paiement enregistré.'),
                      ),
                    )
                  else
                    ..._paiements.map((p) {
                      final montant = p['montant'] ?? 0;
                      final dateStr = (p['date_paiement'] ?? p['date_creation'] ?? '').toString();
                      final creditRef = p['id_credit'] != null ? 'Crédit #${p['id_credit']}' : '';
                      final subtitle = [creditRef, dateStr].where((s) => s.isNotEmpty).join(' • ');
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: widget.primaryGreen.withValues(alpha: 0.12),
                            child: Icon(Icons.payments_rounded, color: widget.primaryGreen),
                          ),
                          title: Text(
                            '- $montant MRU',
                            style: TextStyle(fontWeight: FontWeight.w800, color: widget.primaryGreen),
                          ),
                          subtitle: Text(subtitle),
                          trailing: IconButton(
                            tooltip: 'Supprimer ce paiement',
                            icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB91C1C)),
                            onPressed: () => _supprimerPaiement(p),
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }
}

class WegavAuditPage extends StatefulWidget {
  final String apiBaseUrl;
  final Map<String, String> headers;
  final Color primaryGreen;
  final Color accentGold;
  final Color bgLight;

  const WegavAuditPage({
    super.key,
    required this.apiBaseUrl,
    required this.headers,
    required this.primaryGreen,
    required this.accentGold,
    required this.bgLight,
  });

  @override
  State<WegavAuditPage> createState() => _WegavAuditPageState();
}

class _WegavAuditPageState extends State<WegavAuditPage> {
  final TextEditingController _acteurCtrl = TextEditingController();
  String? _selectedOperation;
  bool _loading = true;
  String? _error;
  List<JsonMap> _logs = [];

  @override
  void initState() {
    super.initState();
    _chargerAudit();
  }

  @override
  void dispose() {
    _acteurCtrl.dispose();
    super.dispose();
  }

  String _url(String path) {
    final base = widget.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base${path.startsWith('/') ? path : '/$path'}';
  }

  String _labelRole(String? role) {
    switch ((role ?? '').toUpperCase()) {
      case 'ELWEGAV':
      case 'EL_WEGAV':
        return 'El Wegav';
      case 'BOUTIQUIER':
        return 'Boutiquier';
      default:
        return role?.trim().isNotEmpty == true ? role! : 'Membre';
    }
  }

  String _titreAction(Map<String, dynamic> item) {
    final op = (item['operation'] ?? '').toString().toUpperCase();
    final table = (item['table_concernee'] ?? '').toString().toUpperCase();

    if (table == 'CARNET' && op == 'UPDATE') {
      return 'Solde du carnet modifié';
    }
    if (table == 'PAIEMENT' && op == 'INSERT') {
      return 'Paiement enregistré';
    }
    if (table == 'CREDIT' && op == 'INSERT') {
      return 'Crédit ajouté';
    }
    if (op == 'DELETE') {
      return 'Suppression effectuée';
    }
    return 'Action enregistrée';
  }

  String _resumeValeurs(Map<String, dynamic> item) {
    final table = (item['table_concernee'] ?? '').toString().toUpperCase();
    final op = (item['operation'] ?? '').toString().toUpperCase();
    final avant = (item['ancienne_valeur'] ?? '').toString();
    final apres = (item['nouvelle_valeur'] ?? '').toString();

    final soldeAvant = RegExp(r'solde=([0-9]+)').firstMatch(avant)?.group(1);
    final soldeApres = RegExp(r'solde=([0-9]+)').firstMatch(apres)?.group(1);
    final montant = RegExp(r'montant=([0-9]+)').firstMatch(apres)?.group(1);

    if (table == 'CARNET' && op == 'UPDATE' && soldeAvant != null && soldeApres != null) {
      return 'Solde passé de $soldeAvant à $soldeApres MRU';
    }
    if (table == 'PAIEMENT' && montant != null) {
      return 'Montant encaissé : $montant MRU';
    }
    if (table == 'CREDIT' && montant != null) {
      return 'Montant du crédit : $montant MRU';
    }
    return 'Mise à jour enregistrée';
  }

  Future<void> _chargerAudit() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final params = <String, String>{'limit': '100'};
    final acteurText = _acteurCtrl.text.trim();
    if (acteurText.isNotEmpty) {
      params['acteur_id'] = acteurText;
    }
    if (_selectedOperation != null && _selectedOperation!.isNotEmpty) {
      params['operation'] = _selectedOperation!;
    }

    final uri = Uri.parse(_url('/boutiquier/audit/'))
        .replace(queryParameters: params);

    try {
      final res = await http.get(uri, headers: widget.headers);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map;
        final rawList = (decoded['results'] as List?) ?? const [];
        if (!mounted) return;
        setState(() {
          _logs = rawList.whereType().map((e) => JsonMap.from(e)).toList();
          _loading = false;
        });
      } else {
        String detail = 'Erreur ${res.statusCode}';
        try {
          final body = jsonDecode(res.body) as Map;
          detail = (body['detail'] ?? body['message'] ?? detail).toString();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.bgLight,
      appBar: AppBar(
        backgroundColor: widget.primaryGreen,
        foregroundColor: Colors.white,
        title: const Text("Journal d'audit — El Wegav"),
        actions: [
          IconButton(
            onPressed: _loading ? null : _chargerAudit,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _acteurCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ID acteur (optionnel)',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                DropdownButton<String?>(
                  value: _selectedOperation,
                  hint: const Text('Action'),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Toutes')),
                  ],
                  onChanged: (v) => setState(() => _selectedOperation = v),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _chargerAudit,
                  style: FilledButton.styleFrom(backgroundColor: widget.primaryGreen),
                  child: const Text('Filtrer'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: widget.primaryGreen))
                : _error != null
                    ? Center(child: Text(_error!, textAlign: TextAlign.center))
                    : _logs.isEmpty
                        ? const Center(child: Text('Aucune activité enregistrée.'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _logs.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final item = _logs[i];
                              final acteur = item['acteur_id'] ?? '-';
                              final dateStr = (item['date_action'] ?? '').toString();
                              return Card(
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: widget.primaryGreen.withValues(alpha: 0.12),
                                    child: Icon(Icons.history_rounded, color: widget.primaryGreen),
                                  ),
                                  title: Text(
                                    _titreAction(item),
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Text(
                                    '${_labelRole(item['acteur_role']?.toString())} #$acteur  •  $dateStr\n'
                                    '${_resumeValeurs(item)}',
                                  ),
                                  isThreeLine: true,
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}