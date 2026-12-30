import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/auth_api_service.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';

/// Change the name and phone number of the signed-in account.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: AuthSession.instance.user?.fullName,
  );
  late final _phone = TextEditingController(
    text: AuthSession.instance.user?.phone,
  );

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AccountForm(
    formKey: _form,
    title: 'Edit',
    highlight: 'profile',
    done: 'Your profile was saved.',
    save: () => AuthApiService().updateProfile(
      fullName: _name.text,
      phone: _phone.text,
    ),
    fields: [
      TextFormField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
        maxLength: 100,
        decoration: const InputDecoration(
          labelText: 'Full name',
          counterText: '',
        ),
        validator: (value) =>
            (value ?? '').trim().length < 2 ? 'Enter your full name' : null,
      ),
      TextFormField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        maxLength: 30,
        decoration: const InputDecoration(
          labelText: 'Phone number (optional)',
          counterText: '',
        ),
      ),
    ],
  );
}

/// Change the password of an account that signs in with one.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController controller,
      String label,
      String? Function(String value) check,
    ) => TextFormField(
      controller: controller,
      obscureText: true,
      decoration: InputDecoration(labelText: label),
      validator: (value) => check(value ?? ''),
    );
    return _AccountForm(
      formKey: _form,
      title: 'Change',
      highlight: 'password',
      done: 'Your password was changed.',
      save: () => AuthApiService().changePassword(
        current: _current.text,
        next: _next.text,
      ),
      fields: [
        field(
          _current,
          'Current password',
          (v) => v.isEmpty ? 'Enter your current password' : null,
        ),
        field(
          _next,
          'New password',
          (v) => v.length < 8 ? 'Use at least 8 characters' : null,
        ),
        field(
          _again,
          'New password again',
          (v) => v != _next.text ? 'The two passwords are different' : null,
        ),
      ],
    );
  }
}

/// A page with a few fields and Save. It closes once they are saved.
class _AccountForm extends StatefulWidget {
  const _AccountForm({
    required this.formKey,
    required this.title,
    required this.highlight,
    required this.fields,
    required this.save,
    required this.done,
  });

  final GlobalKey<FormState> formKey;
  final String title;
  final String highlight;
  final List<Widget> fields;
  final Future<void> Function() save;
  final String done;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!widget.formKey.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save();
      messenger.showSnackBar(SnackBar(content: Text(widget.done)));
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surfaceSoft,
    appBar: AppBar(),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: widget.formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              children: [
                HighlightHeadline(widget.title, highlight: widget.highlight),
                const SizedBox(height: 22),
                for (final field in widget.fields) ...[
                  field,
                  const SizedBox(height: 14),
                ],
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                      error,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
