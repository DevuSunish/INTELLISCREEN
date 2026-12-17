import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Children's names and dates of birth. They are kept on this device only and are never sent to
/// the server, which knows each child by its code. A parent passes a name to an
/// assessor inside the invitation link.
class ChildNames {
  ChildNames([this._storage = const FlutterSecureStorage()]);

  static ChildNames shared = ChildNames();

  final FlutterSecureStorage _storage;
  final Map<int, String> _names = {};

  static String _key(int childId) => 'child_name_$childId';

  Future<String?> read(int childId) async {
    final known = _names[childId];
    if (known != null) return known;
    try {
      final stored = await _storage.read(key: _key(childId));
      if (stored != null) _names[childId] = stored;
      return stored;
    } catch (error) {
      debugPrint('Could not read a child name: $error');
      return null;
    }
  }

  Future<void> save(int childId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _names[childId] = trimmed;
    try {
      await _storage.write(key: _key(childId), value: trimmed);
    } catch (error) {
      debugPrint('Could not store a child name: $error');
    }
  }

  static String _birthKey(int childId) => 'child_dob_$childId';

  Future<DateTime?> readBirthDate(int childId) async {
    try {
      final stored = await _storage.read(key: _birthKey(childId));
      return stored == null ? null : DateTime.tryParse(stored);
    } catch (error) {
      debugPrint('Could not read a date of birth: $error');
      return null;
    }
  }

  Future<void> saveBirthDate(int childId, DateTime date) async {
    try {
      await _storage.write(
        key: _birthKey(childId),
        value: date.toIso8601String(),
      );
    } catch (error) {
      debugPrint('Could not store a date of birth: $error');
    }
  }

  Future<void> remove(int childId) async {
    _names.remove(childId);
    try {
      await _storage.delete(key: _birthKey(childId));
      await _storage.delete(key: _key(childId));
    } catch (error) {
      debugPrint('Could not remove a child name: $error');
    }
  }
}

/// [link] with the child's name added for the person who receives it. The
/// server never sees this part.
String linkWithName(String link, String? name) => name == null
    ? link
    : '$link?n=${base64Url.encode(utf8.encode(name)).replaceAll('=', '')}';

/// The name inside a pasted invitation link, if it has one.
String? nameFromLink(String text) {
  final encoded = RegExp(r'[?&]n=([A-Za-z0-9_-]+)').firstMatch(text)?.group(1);
  if (encoded == null) return null;
  try {
    return utf8.decode(base64Url.decode(base64Url.normalize(encoded)));
  } on FormatException {
    return null;
  }
}
