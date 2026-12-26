/// SPEC-AUTH-001 REQ-019: the device's secure storage (Keychain, Keystore). The app implements it with
/// flutter_secure_storage; nothing else may hold a refresh token.
abstract interface class SecretStore {
  /// Throws when the store cannot be read (a restored backup, a reset key); the caller starts logged out.
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);

  /// Removes everything this app stored (a new install, an unreadable store).
  Future<void> deleteAll();
}

/// For tests: a map, and [failReads] to act like a store that cannot be read.
class MemorySecretStore implements SecretStore {
  final values = <String, String>{};
  bool failReads = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('The secret store cannot be read');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<void> deleteAll() async {
    values.clear();
    failReads = false;
  }
}
