import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../data/phone_contacts.dart';

final phoneContactsSourceProvider = Provider<PhoneContactsSource>((ref) => const FlutterContactsSource());

/// Contacts permission. Re-read it with `ref.invalidate` when the app comes
/// back from Android settings.
class ContactsAccessNotifier extends AsyncNotifier<ContactsAccess> {
  @override
  Future<ContactsAccess> build() => ref.watch(phoneContactsSourceProvider).status();

  /// Shows Android's prompt, or opens app settings when Android won't ask.
  Future<void> allow() async {
    final source = ref.read(phoneContactsSourceProvider);
    if (state.value == ContactsAccess.blocked) {
      await source.openSettings();
      return;
    }
    state = AsyncData<ContactsAccess>(await source.request());
  }
}

final contactsAccessProvider =
    AsyncNotifierProvider<ContactsAccessNotifier, ContactsAccess>(ContactsAccessNotifier.new);

/// "Not now" on the contacts card hides it until the app restarts.
class ContactsCardHidden extends Notifier<bool> {
  @override
  bool build() => false;

  void hide() => state = true;
}

final contactsCardHiddenProvider = NotifierProvider<ContactsCardHidden, bool>(ContactsCardHidden.new);

/// The phone's contacts, in memory only; reloaded when the phone's list
/// changes. Empty without permission.
final phoneContactsProvider = FutureProvider<List<PhoneContact>>((ref) async {
  // Only a changed answer reloads the list, not every re-check on resume.
  final access = await ref.watch(contactsAccessProvider.selectAsync((a) => a));
  if (access != ContactsAccess.granted) return const <PhoneContact>[];
  final source = ref.watch(phoneContactsSourceProvider);
  final sub = source.changes.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return source.load();
});

/// One line of the All contacts list: a friend (with balance), a phone
/// contact who isn't a friend yet, or a friend matched to a contact.
class ContactRow {
  const ContactRow({required this.name, this.phone, this.friend, this.contact});

  final String name;
  final String? phone;
  final Friend? friend;
  final PhoneContact? contact;
}

/// Friends and phone contacts as one A to Z list. A contact whose number
/// matches a friend's (last 10 digits) shows as that friend.
List<ContactRow> mergeContacts(List<Friend> friends, List<PhoneContact> contacts) {
  final byKey = <String, Friend>{
    for (final f in friends)
      if (f.phoneKey != null) f.phoneKey!: f,
  };
  final used = <String>{};
  final rows = <ContactRow>[];
  for (final c in contacts) {
    Friend? match;
    for (final p in c.phones) {
      final f = byKey[LendenRepository.phoneKey(p) ?? ''];
      if (f != null && !used.contains(f.id)) {
        match = f;
        break;
      }
    }
    if (match != null) {
      used.add(match.id);
      rows.add(ContactRow(name: match.name, phone: match.phone, friend: match, contact: c));
    } else {
      rows.add(ContactRow(name: c.name, phone: c.phones.isEmpty ? null : c.phones.first, contact: c));
    }
  }
  for (final f in friends) {
    if (!used.contains(f.id)) rows.add(ContactRow(name: f.name, phone: f.phone, friend: f));
  }
  rows.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return rows;
}

/// Search on name and number, as you type.
bool matchesSearch(String q, String name, String? phone) {
  if (q.isEmpty) return true;
  final lower = q.toLowerCase();
  if (name.toLowerCase().contains(lower)) return true;
  // Numbers only when the search is a number ("98765", "+91 98"), so
  // "98zz" doesn't match on its digits alone.
  if (!RegExp(r'^[\d\s+\-()]+$').hasMatch(q)) return false;
  final digits = q.replaceAll(RegExp(r'\D'), '');
  return digits.isNotEmpty && (phone?.replaceAll(RegExp(r'\D'), '').contains(digits) ?? false);
}

/// True once friends, the permission and (when allowed) the phone's contacts
/// have been read. Until then nobody can say "No friends yet".
final contactsReadyProvider = Provider<bool>((ref) {
  bool done(AsyncValue<Object?> v) => v.hasValue || v.hasError;
  return done(ref.watch(friendsProvider)) &&
      done(ref.watch(contactsAccessProvider)) &&
      done(ref.watch(phoneContactsProvider));
});

/// The merged list, live.
final contactRowsProvider = Provider<List<ContactRow>>((ref) {
  final friends = ref.watch(friendsProvider).value ?? const <Friend>[];
  final contacts = ref.watch(phoneContactsProvider).value ?? const <PhoneContact>[];
  return mergeContacts(friends, contacts);
});
