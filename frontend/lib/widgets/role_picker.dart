import 'package:flutter/material.dart';

import '../models/user_role.dart';
import '../theme/app_colors.dart';
import 'ink_card.dart';

/// "Parent or assessor?" for a new account. Nothing is chosen beforehand and
/// the form cannot be sent without a choice.
class RolePicker extends StatelessWidget {
  const RolePicker({super.key, required this.onChanged});

  final ValueChanged<UserRole> onChanged;

  static String _about(UserRole role) => switch (role) {
    UserRole.parent => 'I add my child and share the report.',
    UserRole.assessor => 'A parent invites me to assess a child.',
  };

  @override
  Widget build(BuildContext context) {
    return FormField<UserRole>(
      validator: (role) =>
          role == null ? 'Please choose Parent or Assessor' : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'I am a *',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          for (final role in UserRole.values)
            Semantics(
              inMutuallyExclusiveGroup: true,
              checked: field.value == role,
              child: InkCard(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                color: field.value == role
                    ? AppColors.spark
                    : AppColors.surfaceWhite,
                onTap: () {
                  field.didChange(role);
                  onChanged(role);
                },
                child: Row(
                  children: [
                    Icon(role.icon, size: 28, color: AppColors.navy),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            role.label,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _about(role),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      field.value == role
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: AppColors.navy,
                    ),
                  ],
                ),
              ),
            ),
          if (field.hasError)
            Text(
              field.errorText!,
              style: const TextStyle(fontSize: 13, color: AppColors.danger),
            ),
        ],
      ),
    );
  }
}
