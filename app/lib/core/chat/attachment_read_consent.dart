import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_settings.dart';
import 'device_conversation_store.dart' show activeAccountProvider;

// SPEC-SRV-002 REQ-017 (OD-8 (A)): whether attachments may go to the AI provider to be read. A device setting in core,
// so the assistant (the sheet) and "내 정보" (the switch) share it without importing each other (SHELL-001 REQ-018).
//
// SPEC-AUTH-001 (owner decision 2026-12-26): each account's own, kept under its ID; the device profile (the
// development server, before any login) keeps the old device-wide key. No account inherits that old value.

enum AttachmentReadConsent {
  /// Never asked: the first readable send shows the sheet.
  unasked,

  /// [보내서 읽기].
  agreed,

  /// [기기에만 두기], or switched off in "내 정보".
  deviceOnly,
}

class AttachmentReadConsentController extends Notifier<AttachmentReadConsent> {
  /// The device profile's key, and the prefix of each account's.
  static const deviceKey = 'attachmentReadConsent';

  /// Where [account]'s choice is kept (null: this device's profile).
  static String keyFor(String? account) =>
      account == null ? deviceKey : '$deviceKey.$account';

  late String _key;

  @override
  AttachmentReadConsent build() {
    // Another conversation owner reads its own choice again.
    _key = keyFor(ref.watch(activeAccountProvider));
    return switch (ref.read(sharedPreferencesProvider).getBool(_key)) {
      true => AttachmentReadConsent.agreed,
      false => AttachmentReadConsent.deviceOnly,
      null => AttachmentReadConsent.unasked,
    };
  }

  Future<void> set(bool agreed) async {
    await ref.read(sharedPreferencesProvider).setBool(_key, agreed);
    state = agreed
        ? AttachmentReadConsent.agreed
        : AttachmentReadConsent.deviceOnly;
  }
}

final attachmentReadConsentProvider =
    NotifierProvider<AttachmentReadConsentController, AttachmentReadConsent>(
      AttachmentReadConsentController.new,
    );
