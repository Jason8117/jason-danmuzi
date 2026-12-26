import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'platform_contacts.dart';
import '../../../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;

/// SPEC-SCHED-001 REQ-020/021: the contacts permission as the assistant needs it.
/// [notAsked] also covers "may be asked again" (Android after one refusal).
enum ContactsPermission {
  granted,
  denied,
  permanentlyDenied,
  notAsked,
  unsupported,
}

/// The device address book. What [readAll] returns stays in memory while matching and is dropped right after:
/// it is never stored, logged or sent (REQ-022).
abstract interface class ContactsPort {
  Future<ContactsPermission> permission();

  /// Shows the OS dialog (only after the app's own consent sheet).
  Future<ContactsPermission> request();

  /// Every contact with its names and numbers.
  Future<List<DeviceContact>> readAll();

  Future<void> openSettings();
}

/// The device adapter; widget tests replace it with a fake (epic D-6).
final contactsPortProvider = Provider<ContactsPort>(
  (ref) => PlatformContacts(),
);

/// REQ-021: [번호 직접 입력] on the consent sheet is remembered for this app run only (memory, not stored).
class ContactsConsentDeclined extends Notifier<bool> {
  @override
  bool build() {
    // SPEC-AUTH-001 AC-022 c: per account.
    ref.watch(accountDataOwnerProvider);
    return false;
  }

  void decline() => state = true;
}

final contactsConsentDeclinedProvider =
    NotifierProvider<ContactsConsentDeclined, bool>(
      ContactsConsentDeclined.new,
    );
