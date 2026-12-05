import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_settings.dart';

// SPEC-SRV-002 REQ-017 (OD-8 (A)): whether attachments may go to the AI provider to be read. A device setting in core,
// so the assistant (the sheet) and "내 정보" (the switch) share it without importing each other (SHELL-001 REQ-018).

enum AttachmentReadConsent {
  /// Never asked: the first readable send shows the sheet.
  unasked,

  /// [보내서 읽기].
  agreed,

  /// [기기에만 두기], or switched off in "내 정보".
  deviceOnly,
}

class AttachmentReadConsentController extends Notifier<AttachmentReadConsent> {
  static const _key = 'attachmentReadConsent';

  @override
  AttachmentReadConsent build() =>
      switch (ref.read(sharedPreferencesProvider).getBool(_key)) {
        true => AttachmentReadConsent.agreed,
        false => AttachmentReadConsent.deviceOnly,
        null => AttachmentReadConsent.unasked,
      };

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
