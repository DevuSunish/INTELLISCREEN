import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';

/// Remembers on this device that the introduction was shown.
class IntroStore {
  IntroStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'intelliscreen_intro_seen';
  final FlutterSecureStorage _storage;

  /// True on a new device. False once seen, while someone is still signed in,
  /// or when the storage cannot be read, so it never gets in the way.
  Future<bool> isDue() async {
    try {
      if (await _storage.read(key: _key) != null) return false;
      return await SessionStore(_storage).load() == null;
    } catch (error) {
      debugPrint('Could not read whether the introduction was shown: $error');
      return false;
    }
  }

  Future<void> markSeen() async {
    try {
      await _storage.write(key: _key, value: 'yes');
    } catch (error) {
      debugPrint('Could not save that the introduction was shown: $error');
    }
  }
}
