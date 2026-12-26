import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kolbi_core/kolbi_core.dart';

// @MX:NOTE: [AUTO] The one place the login's refresh token is written (SPEC-AUTH-001 REQ-019, AC-019 c).
// iOS: Keychain, readable after the first unlock, never synced or restored to another device. Android: the
// package's Keystore-backed storage; its file is left out of backups (android/app/src/main/res/xml).
/// The device's secure storage (flutter_secure_storage 11.2.0).
class DeviceSecretStore implements SecretStore {
  const DeviceSecretStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}
