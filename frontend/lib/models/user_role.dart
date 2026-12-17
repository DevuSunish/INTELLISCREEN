import 'package:flutter/material.dart';

/// Account roles; the value is chosen when the account is created.
enum UserRole {
  parent,
  assessor;

  /// The backend's role value ('parent', 'assessor').
  String get apiValue => name;

  static UserRole fromApi(String value) => UserRole.values.firstWhere(
    (role) => role.name == value,
    orElse: () => UserRole.parent,
  );

  String get label {
    switch (this) {
      case UserRole.parent:
        return 'Parent';
      case UserRole.assessor:
        return 'Assessor';
    }
  }

  /// Longer title shown on the dashboard.
  String get title {
    switch (this) {
      case UserRole.parent:
        return 'Parent / Caregiver';
      case UserRole.assessor:
        return 'Assessor';
    }
  }

  IconData get icon {
    switch (this) {
      case UserRole.parent:
        return Icons.family_restroom_rounded;
      case UserRole.assessor:
        return Icons.assignment_ind_rounded;
    }
  }
}
