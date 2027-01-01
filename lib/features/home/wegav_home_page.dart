import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/token_storage.dart';

typedef JsonMap = Map<String, dynamic>;

class WegavHomePage extends StatefulWidget {
  final String apiBaseUrl;
  final String token;
  final VoidCallback? onLogout;
  final String loginRouteName;

  const WegavHomePage({
    super.key,
    this.apiBaseUrl = 'http://127.0.0.1:8000/api',
    this.token = '',
    this.onLogout,
    this.loginRouteName = '/login',
  });

  @override
  State<WegavHomePage> createState() => _WegavHomePageState();
}

class _WegavHomePageState extends State<WegavHomePage> {
  static const _primaryGreen = Color(0xFF006233);
  static const _accentGold = Color(0xFFFFC400);
  static const _bgLight = Color(0xFFF4F6F5);

  final TextEditingController _searchController = TextEditingController();
  final TokenStorage _storage = TokenStorage();

  bool _loading = true;
  bool _loggingOut = false;
  String? _error;
  String _searchQuery = '';

  JsonMap _stats = {
    'nb_carnets': 0,
    'total_dettes': 0.0,
    'plafond_total': 0.0,
  };
  List<dynamic> _carnets = [];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.trim().toLowerCase());
    });
    _fetchCarnets();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<String> _resolveToken() async {
    if (widget.token.trim().isNotEmpty) return widget.token.trim();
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

  double _toDouble(dynamic val) {
    if (val is num) return val.toDouble();
    return double.tryParse('$val') ?? 0.0;
  }

  String _formatAmount(dynamic val) => '${_toDouble(val).toStringAsFixed(0)} MRU';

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

  Future<void> _fetchCarnets() async {
  setState(() {
    _loading = true;
    _error = null;
  });

  final headers = await _authHeaders();
  final endpoints = ['/carnets/', '/wegav/dashboard/', '/wegav/carnets/'];

  for (final ep in endpoints) {
    try {
      final res = await http.get(Uri.parse(_apiUrl(ep)), headers: headers);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        List<dynamic> carnets = [];
        JsonMap stats = {};

        if (decoded is Map) {
          carnets = (decoded['results'] as List?) ??
              (decoded['carnets'] as List?) ??
              [];
          stats = JsonMap.from((decoded['stats'] as Map?) ?? {});
        } else if (decoded is List) {
          carnets = decoded;
        }

        final totalDettes = stats['total_dettes'] ??
            carnets.fold<double>(
              0,
              (sum, c) => sum + (c is Map ? _toDouble(c['solde_credit']) : 0.0),
            );
        final plafondTotal = stats['plafond_total'] ??
            carnets.fold<double>(
              0,
              (sum, c) => sum + (c is Map ? _toDouble(c['plafond_credit']) : 0.0),
            );

        if (!mounted) return;
        setState(() {
          _carnets = carnets;
          _stats = {
            'nb_carnets': decoded is Map && decoded['count'] != null
                ? decoded['count']
                : (stats['nb_carnets'] ?? carnets.length),
            'total_dettes': totalDettes,
            'plafond_total': plafondTotal,
          };
          _loading = false;
        });
        return;
      }
    } catch (_) {}
  }

  if (!mounted) return;
  setState(() {
    _error = 'Impossible de charger les carnets de la boutique.';
    _loading = false;
  });
}
  Future<void> _openCarnetDetail(Map carnet) async {
    final headers = await _authHeaders(jsonBody: true);
    if (!mounted) return;

    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _WegavCarnetDetailPage(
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
      await _fetchCarnets();
    }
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

  @override
  Widget build(BuildContext context) {
    final filtered = _carnets.where((raw) {
      if (_searchQuery.isEmpty) return true;
      if (raw is! Map) return false;
      return ['client_nom', 'nom', 'prenom', 'telephone', 'id_carnet'].any(
        (k) => (raw[k]?.toString().toLowerCase() ?? '').contains(_searchQuery),
      );
    }).toList();

    return Scaffold(
      backgroundColor: _bgLight,
      appBar: AppBar(
        backgroundColor: _primaryGreen,
        foregroundColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.support_agent_rounded, color: _accentGold),
            SizedBox(width: 10),
            Text('Carenti — El Wegav', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _fetchCarnets,
            icon: const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _loggingOut ? null : _handleLogout,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Déconnexion'),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: [
                    _kpiCard('Carnets', '${_stats['nb_carnets'] ?? 0}', Icons.menu_book_rounded, const Color(0xFF1E6091)),
                    const SizedBox(width: 10),
                    _kpiCard('Dettes boutique', _formatAmount(_stats['total_dettes']), Icons.account_balance_wallet_rounded, const Color(0xFFB91C1C)),
                    const SizedBox(width: 10),
                    _kpiCard('Plafond total', _formatAmount(_stats['plafond_total']), Icons.speed_rounded, _primaryGreen),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Rechercher un carnet (client, téléphone, N°)...',
                      prefixIcon: Icon(Icons.search_rounded, color: _primaryGreen),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: _primaryGreen))
                    : _error != null
                        ? Center(child: Text(_error!))
                        : RefreshIndicator(
                            color: _primaryGreen,
                            onRefresh: _fetchCarnets,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, i) {
                                final c = filtered[i] as Map;
                                final nom = (c['client_nom'] ?? '${c['prenom'] ?? ''} ${c['nom'] ?? ''}').toString().trim();
                                return Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  child: ListTile(
                                    onTap: () => _openCarnetDetail(c),
                                    leading: CircleAvatar(
                                      backgroundColor: _primaryGreen.withValues(alpha: 0.12),
                                      child: const Icon(Icons.menu_book_rounded, color: _primaryGreen),
                                    ),
                                    title: Text('Carnet #${c['id_carnet']} — ${nom.isEmpty ? 'Client' : nom}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    subtitle: Text('Tél: ${c['telephone'] ?? '-'}  •  Plafond: ${_formatAmount(c['plafond_credit'])}'),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _formatAmount(c['solde_credit']),
                                          style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(Icons.chevron_right_rounded),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ],
        ),
      ),
    );
  }
}

class _WegavCarnetDetailPage extends StatefulWidget {
  final String apiBaseUrl;
  final JsonMap carnet;
  final Map<String, String> headers;
  final Color primaryGreen;
  final Color accentGold;
  final Color bgLight;

  const _WegavCarnetDetailPage({
    required this.apiBaseUrl,
    required this.carnet,
    required this.headers,
    required this.primaryGreen,
    required this.accentGold,
    required this.bgLight,
  });

  @override
  State<_WegavCarnetDetailPage> createState() => _WegavCarnetDetailPageState();
}

class _WegavCarnetDetailPageState extends State<_WegavCarnetDetailPage> {
  bool _loading = true;
  bool _hasChanges = false;
  List<JsonMap> _credits = [];
  List<JsonMap> _paiements = [];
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
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? const Color(0xFFB91C1C) : widget.primaryGreen,
      ),
    );
  }

  Future<void> _chargerDetails() async {
    final idCarnet = widget.carnet['id_carnet'];
    setState(() => _loading = true);
    try {
      final res = await http.get(Uri.parse(_url('/carnets/$idCarnet/')), headers: widget.headers);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map;
        final rawCredits = (decoded['credits'] is List) ? decoded['credits'] as List : const [];
        final rawPaiements = (decoded['paiements'] is List)
            ? decoded['paiements'] as List
            : (decoded['historique_paiements'] is List)
                ? decoded['historique_paiements'] as List
                : const [];
        if (!mounted) return;
        setState(() {
          _credits = rawCredits.whereType().map((e) => JsonMap.from(e)).toList();
          _paiements = rawPaiements.whereType().map((e) => JsonMap.from(e)).toList();
          _solde = (decoded['solde_credit'] is num) ? (decoded['solde_credit'] as num).toDouble() : _solde;
          _plafond = (decoded['plafond_credit'] is num) ? (decoded['plafond_credit'] as num).toDouble() : _plafond;
          _loading = false;
        });
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _ajouterCredit() async {
    final idCarnet = widget.carnet['id_carnet'];
    final idClient = widget.carnet['id_utilisateur'];
    final montantCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouveau crédit'),
        content: TextField(
          controller: montantCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Montant (MRU)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: widget.primaryGreen),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    final montant = double.tryParse(montantCtrl.text.trim().replaceAll(',', '.'));
    if (montant == null || montant <= 0 || idClient == null) {
      _snack('Montant ou client invalide.', isError: true);
      return;
    }

    final res = await http.post(
      Uri.parse(_url('/carnets/$idCarnet/credits/')),
      headers: widget.headers,
      body: jsonEncode({'id_client': idClient, 'montant': montant, 'lignes': []}),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      _hasChanges = true;
      _snack('Crédit ajouté.');
      await _chargerDetails();
    } else {
      _snack('Erreur ${res.statusCode}', isError: true);
    }
  }

  Future<void> _ajouterPaiement() async {
  final idCarnet = widget.carnet['id_carnet'];
  final idClient = widget.carnet['id_utilisateur'];
  final montantCtrl = TextEditingController();

  if (_credits.isEmpty) {
    _snack('Aucun crédit à régler sur ce carnet.', isError: true);
    return;
  }

  dynamic selectedCreditId = _credits.first['id_credit'];

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Ajouter un paiement'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<dynamic>(
              value: selectedCreditId,
              decoration: const InputDecoration(labelText: 'Crédit à payer'),
              items: _credits.map((cr) {
                final cid = cr['id_credit'];
                final montantCr = cr['montant'] ?? 0;
                final dateCr = (cr['date_creation'] ?? '').toString();
                return DropdownMenuItem<dynamic>(
                  value: cid,
                  child: Text('Crédit #$cid — $montantCr MRU ($dateCr)'),
                );
              }).toList(),
              onChanged: (val) => setDialogState(() => selectedCreditId = val),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: montantCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Montant payé (MRU)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: widget.primaryGreen),
            child: const Text('Valider'),
          ),
        ],
      ),
    ),
  );

  if (ok != true) return;
  final montant = double.tryParse(montantCtrl.text.trim().replaceAll(',', '.'));
  if (montant == null || montant <= 0 || idClient == null || selectedCreditId == null) {
    _snack('Montant, crédit ou client invalide.', isError: true);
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
    _snack('Erreur ${res.statusCode}', isError: true);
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
        ),
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FloatingActionButton.extended(
              heroTag: 'wg_paiement',
              onPressed: _ajouterPaiement,
              backgroundColor: const Color(0xFF1E6091),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.payments_rounded),
              label: const Text('Paiement'),
            ),
            const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'wg_credit',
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
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Dette totale', style: TextStyle(color: Colors.grey)),
                              Text('${_solde.toStringAsFixed(0)} MRU', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C))),
                              Text('Plafond: ${_plafond.toStringAsFixed(0)} MRU', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            ],
                          ),
                          Text('Tél: ${widget.carnet['telephone'] ?? '-'}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('Crédits', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ..._credits.map((cr) => Card(
                        elevation: 0,
                        child: ListTile(
                          title: Text('${cr['montant'] ?? 0} MRU', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text((cr['date_creation'] ?? '').toString()),
                        ),
                      )),
                  const SizedBox(height: 14),
                  const Text('Paiements', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ..._paiements.map((p) => Card(
                        elevation: 0,
                        child: ListTile(
                          title: Text('- ${p['montant'] ?? 0} MRU', style: TextStyle(fontWeight: FontWeight.w800, color: widget.primaryGreen)),
                          subtitle: Text((p['date_paiement'] ?? p['date_creation'] ?? '').toString()),
                        ),
                      )),
                ],
              ),
      ),
    );
  }
}