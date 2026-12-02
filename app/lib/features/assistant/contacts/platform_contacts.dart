import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:kolbi_core/kolbi_core.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import 'contacts_port.dart';

// @MX:NOTE: [AUTO] The only file that touches the address book (REQ-022, architecture test). Reads names and
// numbers on demand and hands them to matchContacts; nothing here stores, logs or sends them.
// @MX:SPEC: SPEC-SCHED-001
/// [ContactsPort] over `flutter_contacts` (reading) and `permission_handler` (status, request, settings), OD-7 (A).
/// iOS and Android only: web, desktop and the widget-test host report [ContactsPermission.unsupported] without
/// touching a plugin, and a [MissingPluginException] is reported the same way.
class PlatformContacts implements ContactsPort {
  PlatformContacts({bool? supported})
    : _supported =
          supported ?? (!kIsWeb && (Platform.isIOS || Platform.isAndroid));

  final bool _supported;

  static ContactsPermission _map(ph.PermissionStatus status) {
    if (status.isGranted || status.isLimited) return ContactsPermission.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return ContactsPermission.permanentlyDenied;
    }
    return ContactsPermission.denied;
  }

  @override
  Future<ContactsPermission> permission() async {
    if (!_supported) return ContactsPermission.unsupported;
    try {
      final status = await ph.Permission.contacts.status;
      // Not decided yet (or askable again): the app's consent sheet comes first.
      if (status.isDenied) return ContactsPermission.notAsked;
      return _map(status);
    } on MissingPluginException {
      return ContactsPermission.unsupported;
    }
  }

  @override
  Future<ContactsPermission> request() async {
    if (!_supported) return ContactsPermission.unsupported;
    try {
      return _map(await ph.Permission.contacts.request());
    } on MissingPluginException {
      return ContactsPermission.unsupported;
    }
  }

  @override
  Future<List<DeviceContact>> readAll() async {
    if (!_supported) return const [];
    try {
      final contacts = await fc.FlutterContacts.getAll(
        properties: {fc.ContactProperty.phone},
      );
      return [
        for (final c in contacts)
          if ((c.displayName ?? '').trim().isNotEmpty && c.phones.isNotEmpty)
            DeviceContact(
              displayName: c.displayName!.trim(),
              phones: [for (final p in c.phones) p.number],
            ),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<void> openSettings() async {
    if (!_supported) return;
    try {
      await ph.openAppSettings();
    } on MissingPluginException {
      return;
    }
  }
}
