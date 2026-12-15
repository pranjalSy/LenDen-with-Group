import 'dart:async';

import 'package:flutter_contacts/flutter_contacts.dart' as fc;

/// A contact from the phone: only the name and numbers are read, and they
/// stay in memory (TRD Contacts). Nothing is written to the phone.
class PhoneContact {
  const PhoneContact({required this.id, required this.name, required this.phones});

  final String id;
  final String name;
  final List<String> phones;
}

/// Where contacts access stands.
/// [blocked] means Android won't ask again: only app settings can allow it.
enum ContactsAccess { notAsked, granted, denied, blocked }

/// The phone's contacts, behind an interface so tests can fake them.
abstract interface class PhoneContactsSource {
  Future<ContactsAccess> status();
  Future<ContactsAccess> request();
  Future<List<PhoneContact>> load();
  Future<void> openSettings();

  /// Fires when the phone's contact list changes.
  Stream<void> get changes;
}

class FlutterContactsSource implements PhoneContactsSource {
  const FlutterContactsSource();

  static ContactsAccess _map(fc.PermissionStatus s) => switch (s) {
        fc.PermissionStatus.granted || fc.PermissionStatus.limited => ContactsAccess.granted,
        fc.PermissionStatus.notDetermined => ContactsAccess.notAsked,
        fc.PermissionStatus.denied => ContactsAccess.denied,
        _ => ContactsAccess.blocked,
      };

  @override
  Future<ContactsAccess> status() async {
    try {
      return _map(await fc.FlutterContacts.permissions.check(fc.PermissionType.read));
    } on Object {
      return ContactsAccess.denied;
    }
  }

  @override
  Future<ContactsAccess> request() async {
    try {
      return _map(await fc.FlutterContacts.permissions.request(fc.PermissionType.read));
    } on Object {
      return ContactsAccess.denied;
    }
  }

  @override
  Future<List<PhoneContact>> load() async {
    final all = await fc.FlutterContacts.getAll(properties: <fc.ContactProperty>{fc.ContactProperty.phone});
    return <PhoneContact>[
      for (final c in all)
        if ((c.displayName ?? '').trim().isNotEmpty)
          PhoneContact(
            id: c.id ?? c.displayName!,
            name: c.displayName!.trim(),
            phones: <String>{for (final p in c.phones) p.number.trim()}.where((n) => n.isNotEmpty).toList(),
          ),
    ];
  }

  @override
  Future<void> openSettings() => fc.FlutterContacts.permissions.openSettings();

  @override
  Stream<void> get changes => fc.FlutterContacts.onDatabaseChange;
}
