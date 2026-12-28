import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../clock.dart';
import '../config/app_settings.dart';
import 'attachment_files.dart';
import 'chat_carry_store.dart';
import 'device_conversation_store.dart';

/// SPEC-CHAT-001 REQ-001 / SPEC-CHAT-004 REQ-001: the conversation history's store — this device's record for
/// its profile ID. In core so settings can clear it without a feature-to-feature import.
final conversationStoreProvider = Provider<ConversationStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final account = ref.watch(activeAccountProvider);
  return DeviceConversationStore(prefs, account ?? ensureLocalProfileId(prefs));
});

/// What changed the store last: [cleared] only for "모두 지우기", the one change that also closes the pending
/// card (plan.md §A.0 2, MF-1).
@immutable
class ChatStoreChange {
  const ChatStoreChange({this.revision = 0, this.cleared = false});

  final int revision;
  final bool cleared;
}

class ChatStoreChangeNotifier extends Notifier<ChatStoreChange> {
  @override
  ChatStoreChange build() => const ChatStoreChange();

  void notify({required bool cleared}) =>
      state = ChatStoreChange(revision: state.revision + 1, cleared: cleared);
}

/// Bumped after every change made outside the conversation controller's own adds; the controller listens.
final chatStoreChangeProvider =
    NotifierProvider<ChatStoreChangeNotifier, ChatStoreChange>(
      ChatStoreChangeNotifier.new,
    );

// @MX:ANCHOR: [AUTO] Every history change other than an add: delete one / a day, clear, retention, app start.
// @MX:REASON: SPEC-CHAT-004 REQ-008 .. REQ-010 — each goes through the store and then the change signal, so
// an open assistant drops what was deleted at once and nothing deleted comes back.
// @MX:SPEC: SPEC-CHAT-004 REQ-001, REQ-008, REQ-009, REQ-010
/// The history operations settings, the assistant and app start share. Never touches tasks or settings
/// (REQ-013).
class ChatHistory {
  ChatHistory(this._ref);

  final Ref _ref;

  ConversationStore get _store => _ref.read(conversationStoreProvider);

  DateTime get _now => _ref.read(clockProvider)().toUtc();

  ChatRetention get _retention => _ref.read(settingsProvider).chatRetention;

  void _changed({bool cleared = false}) =>
      _ref.read(chatStoreChangeProvider.notifier).notify(cleared: cleared);

  AttachmentFileStore get _files => _ref.read(attachmentFileStoreProvider);

  /// SPEC-CHAT-005 design.md §11.5: bumped by every [clearAll], so a send that started before it does not
  /// write its entry afterwards (audit 2 N7).
  int clearGeneration = 0;

  /// SPEC-CHAT-005 REQ-020 (OD-11): the attachment files no entry points at go; the record is read when the
  /// sweep's turn comes on the file store's queue.
  Future<void> sweepFiles() => _files.sweep(
    () async => (
      entries: _store.entries.whereType<UserAttachment>().toList(),
      hidden: _store.hiddenNewerRecord,
    ),
  );

  /// REQ-008: removes what is older than the retention; signals only when something went.
  void purge() {
    if (_store.purge(_now, _retention)) _changed();
    sweepFiles();
  }

  /// REQ-011 / REQ-012: removes these entries only; the pending card stays.
  void remove(Iterable<String> ids) {
    _store.removeMany(ids);
    _changed();
    sweepFiles();
  }

  /// REQ-010: this profile's record and attachments; the pending card closes. SPEC-AUTH-001 design.md §9.4:
  /// another account's kept record and files stay.
  void clearAll() {
    _store.clear();
    // SPEC-CHAT-003 REQ-016: the share notice shows again after "대화 모두 지우기".
    _ref.read(sharedPreferencesProvider).remove(chatShareNoticeSeenKey);
    // SPEC-MEM-001 REQ-007: the carry line goes with the record (its source sentence is gone anyway).
    _ref.read(chatCarryStoreProvider).clear();
    clearGeneration++;
    _files.clearAll();
    _changed(cleared: true);
  }

  /// REQ-008: app start. SPEC-AUTH-001 design.md §9.4: other profiles' records are kept hidden, not purged.
  void start() {
    _store.purge(_now, _retention);
    _changed();
    sweepFiles();
  }
}

final chatHistoryProvider = Provider<ChatHistory>(ChatHistory.new);

/// SPEC-CHAT-003 REQ-016: the share notice was shown once on this device (outside the conversation record).
const chatShareNoticeSeenKey = 'chat.shareNoticeSeen';
