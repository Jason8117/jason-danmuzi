import 'package:meta/meta.dart';

/// One contact as the device read it. Lives in memory only while searching (SPEC-SCHED-001 REQ-022).
@immutable
class DeviceContact {
  const DeviceContact({required this.displayName, required this.phones});

  final String displayName;

  /// In the order the contact stores them.
  final List<String> phones;
}

/// A contact that matched, with the one number the app would call.
@immutable
class ContactCandidate {
  const ContactCandidate({required this.displayName, required this.phone});

  final String displayName;
  final String phone;

  @override
  bool operator ==(Object other) =>
      other is ContactCandidate &&
      other.displayName == displayName &&
      other.phone == phone;

  @override
  int get hashCode => Object.hash(displayName, phone);

  @override
  String toString() => 'ContactCandidate($displayName)';
}

const maxContactCandidates = 5;

final _space = RegExp(r'\s+');
final _nonDigit = RegExp(r'\D');

String _norm(String text) => text.replaceAll(_space, '').toLowerCase();

/// Digits with a +82 / 82 prefix turned into the leading 0, so "+82 10-…" and "010-…" are the same number.
String _digitsOf(String phone) {
  var digits = phone.replaceAll(_nonDigit, '');
  if (digits.startsWith('82') && phone.trim().startsWith('+'))
    digits = '0${digits.substring(2)}';
  return digits;
}

String? _preferredPhone(List<String> phones) {
  final usable = [
    for (final p in phones)
      if (_digitsOf(p).length >= 7) p,
  ];
  if (usable.isEmpty) return null;
  return usable.firstWhere(
    (p) => _digitsOf(p).startsWith('010'),
    orElse: () => usable.first,
  );
}

/// 0 = equal, 1 = one contains the other, null = no match. A one-letter side never matches by containment.
int? _rank(String query, String name) {
  if (query.isEmpty || name.isEmpty) return null;
  if (query == name) return 0;
  final shorter = query.length <= name.length ? query : name;
  if (shorter.length < 2) return null;
  return name.contains(query) || query.contains(name) ? 1 : null;
}

// @MX:NOTE: [AUTO] Deliberately shallow (REQ-024, 12 §1.2): no word lists, edit distance or initial-consonant
// search on the device. Titles such as 엄마/어머니 come from the server AI's contactQueries.
// @MX:SPEC: SPEC-SCHED-001
/// Contacts matching any of [queries] after removing spaces and lower-casing: equal names first, then names that
/// contain or are contained in a query. One candidate per number, at most five.
List<ContactCandidate> matchContacts(
  List<String> queries,
  List<DeviceContact> contacts,
) {
  final normalized = [for (final q in queries) _norm(q)];
  final found =
      <({int rank, int query, int order, ContactCandidate candidate})>[];
  for (final (order, contact) in contacts.indexed) {
    final phone = _preferredPhone(contact.phones);
    if (phone == null) continue;
    final name = _norm(contact.displayName);
    int? best;
    int bestQuery = 0;
    for (final (i, q) in normalized.indexed) {
      final r = _rank(q, name);
      if (r != null && (best == null || r < best)) {
        best = r;
        bestQuery = i;
      }
    }
    if (best == null) continue;
    found.add((
      rank: best,
      query: bestQuery,
      order: order,
      candidate: ContactCandidate(
        displayName: contact.displayName,
        phone: phone,
      ),
    ));
  }
  found.sort((a, b) {
    final r = a.rank.compareTo(b.rank);
    if (r != 0) return r;
    final q = a.query.compareTo(b.query);
    return q != 0 ? q : a.order.compareTo(b.order);
  });
  final seen = <String>{};
  final result = <ContactCandidate>[];
  for (final f in found) {
    if (!seen.add(_digitsOf(f.candidate.phone))) continue;
    result.add(f.candidate);
    if (result.length == maxContactCandidates) break;
  }
  return result;
}

/// "010-••••-5678": the middle of the number hidden, for the pick card.
String maskPhoneMiddle(String phone) {
  final digits = _digitsOf(phone);
  if (digits.length < 7) return '••••';
  final head = digits.startsWith('02') ? '02' : digits.substring(0, 3);
  return '$head-••••-${digits.substring(digits.length - 4)}';
}
