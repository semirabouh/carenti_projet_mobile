import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api_client.dart';

class ClientRegisterPage extends StatefulWidget {
  const ClientRegisterPage({super.key});

  @override
  State<ClientRegisterPage> createState() => _ClientRegisterPageState();
}

class _ClientRegisterPageState extends State<ClientRegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _prenomController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _apiClient = ApiClient();

  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  static const _primaryGreen = Color(0xFF006233);
  static const _accentGold = Color(0xFFFFC400);

  String? _validateName(String? value, String label) {
    final text = (value ?? '').trim();
    if (text.isEmpty) {
      return 'Veuillez saisir votre $label.';
    }
    if (text.length < 2) {
      return 'Le $label doit contenir au moins 2 caractères.';
    }
    if (text.length > 50) {
      return 'Le $label ne doit pas dépasser 50 caractères.';
    }
    return null;
  }

  String? _validateMauritanianPhone(String? value) {
    final phone = (value ?? '').trim();
    if (phone.isEmpty) {
      return 'Veuillez saisir votre numéro de téléphone.';
    }
    // Exactement 8 chiffres, commençant par 2, 3 ou 4
    if (!RegExp(r'^[234]\d{7}$').hasMatch(phone)) {
      return 'Numéro invalide (8 chiffres commençant par 2, 3 ou 4).';
    }
    // Refuse les 8 mêmes chiffres (ex: 22222222, 33333333, 44444444)
    if (RegExp(r'^(\d)\1{7}$').hasMatch(phone)) {
      return 'Le numéro ne peut pas être une suite du même chiffre.';
    }
    // Refuse les suites de 6 zéros ou plus (ex: 32000000)
    if (RegExp(r'0{6,}$').hasMatch(phone)) {
      return 'Ce numéro ne semble pas valide (trop de zéros répétés).';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Veuillez saisir un mot de passe.';
    }
    if (password.length != 6) {
      return 'Le mot de passe doit contenir exactement 6 caractères.';
    }
    final hasLetter = RegExp(r'[A-Za-z]').hasMatch(password);
    final hasDigit = RegExp(r'\d').hasMatch(password);
    if (!hasLetter || !hasDigit) {
      return 'Le mot de passe doit contenir des lettres et des chiffres.';
    }
    return null;
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // À adapter selon l'URL exacte de ton endpoint Django d'inscription client
      await _apiClient.dio.post(
        '/api/auth/register/',
        data: {
          'nom': _nomController.text.trim(),
          'prenom': _prenomController.text.trim(),
          'telephone': _phoneController.text.trim(),
          'mot_de_passe': _passwordController.text,
          'role': 'CLIENT',
        },
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inscription réussie ! Vous pouvez vous connecter.'),
          backgroundColor: _primaryGreen,
        ),
      );
      Navigator.of(context).pop();
    } on DioException catch (e) {
      setState(() {
        _errorMessage = ApiClient.extractErrorMessage(e);
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'Réponse inattendue du serveur.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _nomController.dispose();
    _prenomController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF8FAF9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _primaryGreen,
        title: const Text(
          'Inscription Client',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: _primaryGreen,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.person_add_alt_1_rounded,
                      color: _accentGold,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Créer un compte Client',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: _primaryGreen,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Réservé aux nouveaux clients Carenti',
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _nomController,
                            maxLength: 50,
                            textInputAction: TextInputAction.next,
                            validator: (v) => _validateName(v, 'nom'),
                            decoration: _inputDecoration(
                              label: 'Nom',
                              icon: Icons.badge_outlined,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _prenomController,
                            maxLength: 50,
                            textInputAction: TextInputAction.next,
                            validator: (v) => _validateName(v, 'prénom'),
                            decoration: _inputDecoration(
                              label: 'Prénom',
                              icon: Icons.person_outline,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.number,
                            maxLength: 8,
                            textInputAction: TextInputAction.next,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            validator: _validateMauritanianPhone,
                            decoration: _inputDecoration(
                              label: 'Téléphone',
                              hint: 'Ex: 22123456',
                              icon: Icons.phone_outlined,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            maxLength: 6,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) =>
                                _isLoading ? null : _register(),
                            validator: _validatePassword,
                            decoration: _inputDecoration(
                              label: 'Mot de passe (6 caractères)',
                              hint: 'Ex: Ab1234',
                              icon: Icons.lock_outline,
                              suffixIcon: IconButton(
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_errorMessage != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.red.shade200),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: Colors.red.shade800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          SizedBox(
                            height: 50,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _register,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primaryGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'S’inscrire',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}