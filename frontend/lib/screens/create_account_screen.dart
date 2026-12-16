import 'package:flutter/material.dart';

import '../models/user_role.dart';
import '../services/api_client.dart';
import '../services/auth_api_service.dart';

/// Registers a new account. On success the account is signed in and the screen
/// pops with the [AuthUser]; the sign-in screen then opens the dashboard.
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key, this.authService});

  final AuthApiService? authService;

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AuthApiService _auth = widget.authService ?? AuthApiService();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  UserRole _role = UserRole.parent;
  bool _passwordVisible = false;
  bool _saving = false;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phonePattern = RegExp(r'^\+?[0-9 ()\-]+$');

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final phone = _phoneController.text.trim();
      final user = await _auth.register(
        fullName: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        role: _role.apiValue,
        phone: phone.isEmpty ? null : phone,
      );
      if (mounted) Navigator.of(context).pop(user);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
          content: Text(error.message),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: Color(0xFF334155),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          tooltip: 'Back to Sign In',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Create Account',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                elevation: 1,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Your details',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Fields marked * are required. You will use the email and password to sign in.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 20),

                        const Text('I am a *', style: _label),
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
                            prefixIcon: Icon(
                              Icons.person_outline_rounded,
                              size: 20,
                            ),
                          ),
                          validator: (value) => (value ?? '').trim().length < 2
                              ? 'Please enter your full name'
                              : null,
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Email Address *',
                            hintText: 'name@example.com',
                            prefixIcon: Icon(
                              Icons.mail_outline_rounded,
                              size: 20,
                            ),
                          ),
                          validator: (value) =>
                              _emailPattern.hasMatch((value ?? '').trim())
                              ? null
                              : 'Please enter a valid email address',
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone Number (optional)',
                            hintText: '+91 98765 43210',
                            prefixIcon: Icon(Icons.phone_outlined, size: 20),
                          ),
                          validator: (value) {
                            final phone = (value ?? '').trim();
                            if (phone.isEmpty) return null;
                            final digits = phone
                                .replaceAll(RegExp(r'[^0-9]'), '')
                                .length;
                            if (!_phonePattern.hasMatch(phone) ||
                                digits < 7 ||
                                digits > 15) {
                              return 'Please enter a valid phone number';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _passwordController,
                          obscureText: !_passwordVisible,
                          decoration: InputDecoration(
                            labelText: 'Password *',
                            helperText: 'At least 8 characters',
                            prefixIcon: const Icon(
                              Icons.lock_outline_rounded,
                              size: 20,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _passwordVisible
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 20,
                              ),
                              tooltip: _passwordVisible
                                  ? 'Hide password'
                                  : 'Show password',
                              onPressed: () => setState(
                                () => _passwordVisible = !_passwordVisible,
                              ),
                            ),
                          ),
                          validator: (value) => (value ?? '').length < 8
                              ? 'Password must be at least 8 characters'
                              : null,
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _confirmController,
                          obscureText: !_passwordVisible,
                          decoration: const InputDecoration(
                            labelText: 'Confirm Password *',
                            prefixIcon: Icon(
                              Icons.lock_reset_rounded,
                              size: 20,
                            ),
                          ),
                          validator: (value) =>
                              value != _passwordController.text
                              ? 'Passwords do not match'
                              : null,
                        ),
                        const SizedBox(height: 24),

                        ElevatedButton.icon(
                          onPressed: _saving ? null : _create,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 18,
                                ),
                          label: Text(
                            _saving ? 'Creating account…' : 'Create Account',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Already have an account? Sign in'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
