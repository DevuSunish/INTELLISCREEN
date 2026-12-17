import 'package:flutter/material.dart';

import '../models/user_role.dart';
import '../services/api_client.dart';
import '../services/auth_api_service.dart';

/// Asks for what Google does not provide (role and phone) on a first Google
/// sign-in, then pops with the signed-in [AuthUser].
class GoogleProfileScreen extends StatefulWidget {
  const GoogleProfileScreen({
    super.key,
    required this.idToken,
    required this.email,
    this.fullName,
    this.authService,
  });

  final String idToken;
  final String email;
  final String? fullName;
  final AuthApiService? authService;

  @override
  State<GoogleProfileScreen> createState() => _GoogleProfileScreenState();
}

class _GoogleProfileScreenState extends State<GoogleProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AuthApiService _auth = widget.authService ?? AuthApiService();
  late final _nameController = TextEditingController(text: widget.fullName);
  final _phoneController = TextEditingController();

  UserRole _role = UserRole.parent;
  bool _saving = false;

  static final _phonePattern = RegExp(r'^\+?[0-9 ()\-]+$');

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String? _checkPhone(String? value) {
    final phone = (value ?? '').trim();
    if (phone.isEmpty) return null;
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '').length;
    return _phonePattern.hasMatch(phone) && digits >= 7 && digits <= 15
        ? null
        : 'Please enter a valid phone number';
  }

  Future<void> _continue() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final phone = _phoneController.text.trim();
      final result = await _auth.signInWithGoogle(
        idToken: widget.idToken,
        fullName: _nameController.text.trim(),
        role: _role.apiValue,
        phone: phone.isEmpty ? null : phone,
      );
      if (mounted) Navigator.of(context).pop(result.user);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Finish signing up')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Signed in with Google as ${widget.email}'),
                    const SizedBox(height: 20),
                    const Text('I am a *'),
                    const SizedBox(height: 8),
                    SegmentedButton<UserRole>(
                      segments: [
                        for (final role in UserRole.values)
                          ButtonSegment<UserRole>(
                            value: role,
                            label: Text(role.label),
                            icon: Icon(role.icon, size: 18),
                          ),
                      ],
                      selected: {_role},
                      onSelectionChanged: (selection) =>
                          setState(() => _role = selection.first),
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 100,
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        counterText: '',
                      ),
                      validator: (value) => (value ?? '').trim().length < 2
                          ? 'Please enter your full name'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (optional)',
                        hintText: '+91 98765 43210',
                      ),
                      validator: _checkPhone,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _saving ? null : _continue,
                      child: Text(_saving ? 'Saving…' : 'Continue'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
