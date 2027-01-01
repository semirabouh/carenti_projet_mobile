import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../auth/login_page.dart';

class ClientHomePage extends StatefulWidget {
  const ClientHomePage({super.key});

  @override
  State<ClientHomePage> createState() => _ClientHomePageState();
}

class _ClientHomePageState extends State<ClientHomePage> {
  final ApiClient _api = ApiClient();

  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _carnet;

  @override
  void initState() {
    super.initState();
    _loadCarnet();
  }

  Future<void> _loadCarnet() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // 1. Récupérer le(s) carnet(s) du client connecté
      final listRes = await _api.dio.get('/api/carnets/');
      final listData = listRes.data;

      List carnets = const [];
      if (listData is List) {
        carnets = listData;
      } else if (listData is Map) {
        if (listData['results'] is List) {
          carnets = listData['results'] as List;
        } else if (listData['carnets'] is List) {
          carnets = listData['carnets'] as List;
        }
      }

      if (carnets.isEmpty) {
        if (!mounted) return;
        setState(() {
          _carnet = null;
          _loading = false;
        });
        return;
      }

      final firstCarnet = Map<String, dynamic>.from(carnets.first as Map);
      final carnetId = firstCarnet['id_carnet'] ?? firstCarnet['id'];

      // 2. Charger le détail complet (credits avec libelle + paiements)
      Map<String, dynamic> detailData = firstCarnet;
      if (carnetId != null) {
        final detailRes = await _api.dio.get('/api/carnets/$carnetId/');
        if (detailRes.data is Map) {
          final rawDetail = Map<String, dynamic>.from(detailRes.data as Map);
          detailData = rawDetail['carnet'] is Map
              ? Map<String, dynamic>.from(rawDetail['carnet'] as Map)
              : rawDetail;
        }
      }

      if (!mounted) return;
      setState(() {
        _carnet = detailData;
        _loading = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      if (e.response?.statusCode == 401) {
        await _logout();
        return;
      }
      setState(() {
        _error = ApiClient.extractErrorMessage(e);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _confirmAndLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB42318),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Déconnexion'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _logout();
    }
  }

  Future<void> _logout() async {
    await _api.storage.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  String _formatMru(double value) {
    final isWhole = value % 1 == 0;
    return '${value.toStringAsFixed(isWhole ? 0 : 2)} MRU';
  }

  String _creditLibelle(Map<String, dynamic> credit) {
    final lib = credit['libelle']?.toString().trim();
    if (lib != null && lib.isNotEmpty) return lib;
    final lignes = credit['lignes'];
    if (lignes is List && lignes.isNotEmpty) {
      return lignes
          .map((l) {
            final map = l is Map ? Map<String, dynamic>.from(l) : <String, dynamic>{};
            return '${map['nom'] ?? 'Article'} ${map['quantite'] ?? ''}'.trim();
          })
          .join(', ');
    }
    return 'Crédit divers';
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF0F6B4B);
    const accentGold = Color(0xFFD4A017);
    const bgCanvas = Color(0xFFF4F6F5);

    final carnet = _carnet;
    final credits = (carnet?['credits'] as List?) ?? const [];
    final paiements = (carnet?['paiements'] as List?) ?? const [];

    final detteTotale = _toDouble(carnet?['solde_credit']);
    final plafond = _toDouble(carnet?['plafond_credit']);
    final resteDisponible = (plafond - detteTotale).clamp(0.0, double.infinity);
    final totalPaye = paiements.fold<double>(
      0.0,
      (sum, p) {
        final map = p is Map ? Map<String, dynamic>.from(p) : <String, dynamic>{};
        return sum + _toDouble(map['montant'] ?? map['montant_payer']);
      },
    );
    final ratio = plafond > 0 ? (detteTotale / plafond).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      backgroundColor: bgCanvas,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF14201A),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Carenti — Client',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: primaryGreen,
              ),
            ),
            Text(
              carnet != null
                  ? 'Carnet #${carnet['id_carnet'] ?? ''}'
                  : 'Mon carnet',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton.icon(
              onPressed: _confirmAndLogout,
              icon: const Icon(Icons.logout_rounded, size: 17),
              label: const Text('Déconnexion'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB42318),
                backgroundColor: const Color(0xFFFEF3F2),
                side: const BorderSide(color: Color(0xFFFECDCA)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: primaryGreen))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE5EAE7)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFB42318),
                            size: 36,
                          ),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 14),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: primaryGreen,
                            ),
                            onPressed: _loadCarnet,
                            child: const Text('Réessayer'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : carnet == null
                  ? const Center(
                      child: Text('Aucun carnet trouvé pour ce compte.'),
                    )
                  : RefreshIndicator(
                      color: primaryGreen,
                      onRefresh: _loadCarnet,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          // Carte récapitulative : Totalité des dettes + Plafond + Jauge
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0F6B4B), Color(0xFF194D3B)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryGreen.withValues(alpha: 0.22),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Totalité des dettes',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${(ratio * 100).toStringAsFixed(0)}% du plafond',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _formatMru(detteTotale),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 8,
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.18,
                                    ),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      ratio > 0.85
                                          ? const Color(0xFFF97066)
                                          : accentGold,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _SummaryMetric(
                                        label: 'Plafond',
                                        value: _formatMru(plafond),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _SummaryMetric(
                                        label: 'Disponible',
                                        value: _formatMru(resteDisponible),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _SummaryMetric(
                                        label: 'Total payé',
                                        value: _formatMru(totalPaye),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 22),
                          const _SectionHeader(
                            title: 'Crédits enregistrés',
                            icon: Icons.receipt_long_rounded,
                          ),
                          const SizedBox(height: 10),
                          if (credits.isEmpty)
                            const _EmptyStateCard(
                              message: 'Aucun crédit enregistré.',
                            )
                          else
                            ...credits.map((c) {
                              final map = Map<String, dynamic>.from(c as Map);
                              final montant = _toDouble(map['montant']);
                              final date = (map['date_creation'] ??
                                      map['date_credit'] ??
                                      '')
                                  .toString();
                              return _HistoryCard(
                                amount: _formatMru(montant),
                                subtitle: date.isNotEmpty
                                    ? '${_creditLibelle(map)} • $date'
                                    : _creditLibelle(map),
                                badgeText: 'Crédit',
                                badgeBg: const Color(0xFFFEF3C7),
                                badgeFg: const Color(0xFF92400E),
                              );
                            }),

                          const SizedBox(height: 22),
                          const _SectionHeader(
                            title: 'Paiements effectués',
                            icon: Icons.payments_rounded,
                          ),
                          const SizedBox(height: 10),
                          if (paiements.isEmpty)
                            const _EmptyStateCard(
                              message: 'Aucun paiement enregistré.',
                            )
                          else
                            ...paiements.map((p) {
                              final map = Map<String, dynamic>.from(p as Map);
                              final montant = _toDouble(
                                map['montant'] ?? map['montant_payer'],
                              );
                              final date = (map['date_paiement'] ?? '')
                                  .toString();
                              return _HistoryCard(
                                amount: _formatMru(montant),
                                subtitle: date.isNotEmpty ? date : 'Paiement',
                                badgeText: 'Payé',
                                badgeBg: const Color(0xFFDCFCE7),
                                badgeFg: const Color(0xFF166534),
                              );
                            }),
                        ],
                      ),
                    ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF0F6B4B)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF14201A),
          ),
        ),
      ],
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final String amount;
  final String subtitle;
  final String badgeText;
  final Color badgeBg;
  final Color badgeFg;

  const _HistoryCard({
    required this.amount,
    required this.subtitle,
    required this.badgeText,
    required this.badgeBg,
    required this.badgeFg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5EAE7)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  amount,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF14201A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF5A655F),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: badgeFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  final String message;

  const _EmptyStateCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5EAE7)),
      ),
      child: Text(message, style: const TextStyle(color: Color(0xFF5A655F))),
    );
  }
}