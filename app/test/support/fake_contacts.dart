import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:flutter/services.dart';
import 'package:kolbi_core/kolbi_core.dart';

/// The device contacts in tests (SPEC-SCHED-001): no real address book, no plugin.
class FakeContacts implements ContactsPort {
  FakeContacts({
    this.status = ContactsPermission.notAsked,
    this.onRequest = ContactsPermission.granted,
    this.contacts = const [],
    this.missingPlugin = false,
  });

  ContactsPermission status;
  ContactsPermission onRequest;
  List<DeviceContact> contacts;
  bool missingPlugin;
  int requests = 0;
  int searches = 0;
  int settingsOpened = 0;

  @override
  Future<ContactsPermission> permission() async {
    if (missingPlugin) throw MissingPluginException('no contacts plugin');
    return status;
  }

  @override
  Future<ContactsPermission> request() async {
    requests++;
    status = onRequest;
    return status;
  }

  @override
  Future<List<DeviceContact>> readAll() async {
    searches++;
    return contacts;
  }

  @override
  Future<void> openSettings() async {
    settingsOpened++;
  }
}
