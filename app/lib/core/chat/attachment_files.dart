import 'dart:async';
import 'dart:io' show Directory, File, FileSystemEntity, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:path_provider/path_provider.dart';

import 'device_conversation_store.dart' show activeAccountProvider;

// SPEC-CHAT-005 design.md §11 (OD-3, OD-11): attachments live only on this device, in the app's cache folder
// `chat_attachments/` (no backup), or — on the web, desktop and in widget tests — in memory for the session.
// Nothing here reaches the server.

/// What a picker returned: the picked name, size and type, and either the bytes (web) or the plugin's
/// temporary copy ([path], deleted once copied).
@immutable
class PickedAttachment {
  const PickedAttachment({
    required this.kind,
    required this.name,
    required this.size,
    required this.mime,
    this.bytes,
    this.path,
  });

  final AttachmentKind kind;
  final String name;
  final int size;
  final String mime;
  final Uint8List? bytes;
  final String? path;
}

/// The history a sweep reads when its turn comes: the attachment entries, and whether a newer record was
/// hidden (then the references are unknown and nothing is swept).
typedef AttachmentRecord = ({List<UserAttachment> entries, bool hidden});

// @MX:WARN: [AUTO] Copies, sweeps, releases and clear-all run one after another on one queue; a failed job is
// swallowed so the next still runs.
// @MX:REASON: audit S5 / 2nd S3: a sweep reads the record only when its turn comes and protected entries keep
// their files, so a send in flight never loses its new file to another path's sweep (AC-024 (12)).
/// The attachment file store (design.md §11.5). [save], [sweep], [release] and [clearAll] are queued.
abstract class AttachmentFileStore {
  Future<void> _tail = Future.value();
  final _protected = <String>{};

  /// False for the in-memory store: reopening the app starts empty.
  bool get persistent;

  Future<T?> _enqueue<T>(Future<T> Function() job) {
    final result = Completer<T?>();
    _tail = _tail.then((_) async {
      try {
        result.complete(await job());
      } catch (_) {
        result.complete(null);
      }
    });
    return result.future;
  }

  /// Finishes once every job queued so far has run.
  Future<void> whenIdle() => _tail;

  /// No file is left (SPEC-AUTH-001 AC-022 m: a wipe that left one is tried again).
  Future<bool> isEmpty() async => (await list()).isEmpty;

  /// Copies [picked] as `{entryId}-{n}.{ext}` and returns the names (in order).
  Future<List<String>> save(
    String entryId,
    List<PickedAttachment> picked,
  ) async {
    final names = [
      for (final (i, p) in picked.indexed)
        attachmentFileName(entryId, i, p.name),
    ];
    await _enqueue(() async {
      for (final (i, p) in picked.indexed) {
        await copyIn(names[i], p);
      }
    });
    return names;
  }

  /// [entryId]'s files are kept by every sweep until [release].
  void protect(String entryId) => _protected.add(entryId);

  /// Queued after the record was written, so a sweep before it still keeps the files.
  Future<void> release(String entryId) =>
      _enqueue(() async => _protected.remove(entryId));

  /// Deletes what [attachmentFilesToSweep] picks, reading the record when its turn comes.
  Future<void> sweep(Future<AttachmentRecord> Function() record) =>
      _enqueue(() async {
        final read = await record();
        final folder = await list();
        final delete = attachmentFilesToSweep(
          entries: read.entries,
          folder: folder,
          protectedEntryIds: {..._protected},
          hiddenNewerRecord: read.hidden,
        );
        for (final name in delete) {
          await remove(name);
        }
      });

  /// SPEC-AUTH-001 design.md §9.4: the first account to finish consent takes over this device profile's
  /// files once. Each file is copied into [target], then removed here.
  Future<void> moveTo(AttachmentFileStore target) => _enqueue(() async {
    for (final name in (await list()).keys) {
      final bytes = await open(name);
      if (bytes == null) continue;
      await target.copyIn(
        name,
        PickedAttachment(
          kind: AttachmentKind.file,
          name: name,
          size: bytes.length,
          mime: 'application/octet-stream',
          bytes: bytes,
        ),
      );
      await remove(name);
    }
  });

  /// Every file goes (대화 모두 지우기).
  Future<void> clearAll() => _enqueue(() async {
    for (final name in (await list()).keys) {
      await remove(name);
    }
  });

  /// Whether [name] is here; a name with a path part is never opened.
  Future<bool> exists(String name);

  /// The bytes of [name], or null.
  Future<Uint8List?> open(String name);

  /// Deletes the plugins' temporary copies of [picked] (never the user's originals).
  Future<void> discardPicked(List<PickedAttachment> picked);

  @protected
  Future<void> copyIn(String name, PickedAttachment picked);

  @protected
  Future<Map<String, int>> list();

  @protected
  Future<void> remove(String name);
}

/// The session store of the web, desktop and widget tests. Tests can hold copies ([holdCopies]), fail the
/// next copies ([failCopies]) and read the temporary paths it was asked to discard ([discarded]).
class MemoryAttachmentFileStore extends AttachmentFileStore {
  MemoryAttachmentFileStore({this.persistent = false});

  @override
  final bool persistent;

  final files = <String, Uint8List>{};

  /// Paths [discardPicked] was given.
  final discarded = <String>[];

  /// While set, every copy waits for it.
  Completer<void>? holdCopies;

  /// This many next copies fail.
  int failCopies = 0;

  @override
  Future<bool> exists(String name) async =>
      isAttachmentFileName(name) && files.containsKey(name);

  @override
  Future<Uint8List?> open(String name) async =>
      isAttachmentFileName(name) ? files[name] : null;

  @override
  Future<void> discardPicked(List<PickedAttachment> picked) async {
    for (final p in picked) {
      if (p.path case final path?) discarded.add(path);
    }
  }

  @override
  Future<void> copyIn(String name, PickedAttachment picked) async {
    await holdCopies?.future;
    if (failCopies > 0) {
      failCopies--;
      throw StateError('copy failed');
    }
    files[name] = picked.bytes ?? Uint8List(0);
  }

  @override
  Future<Map<String, int>> list() async => {
    for (final MapEntry(:key, :value) in files.entries) key: value.length,
  };

  /// This many next removes fail (an app stopped in the middle of a wipe, SPEC-AUTH-001 AC-022 m).
  int failRemoves = 0;

  @override
  Future<void> remove(String name) async {
    if (failRemoves > 0) {
      failRemoves--;
      throw StateError('remove failed');
    }
    files.remove(name);
  }
}

/// iOS and Android: `getApplicationCacheDirectory()/chat_attachments/` (read by the app only, not backed up).
/// SPEC-AUTH-001 design.md §9.4: an account's files sit in `chat_attachments/<account>/`, so a sweep or clear
/// of one account never reaches another's (the folder lists files only, never the account folders).
class DeviceAttachmentFileStore extends AttachmentFileStore {
  DeviceAttachmentFileStore({this.account});

  final String? account;

  @override
  bool get persistent => true;

  Future<Directory>? _dir;

  // Sync audit 1 N6: a failed lookup is not kept (the handler runs after the assignment), so the next copy or
  // sweep tries again.
  Future<Directory> get _folder => _dir ??=
      () async {
        final root =
            '${(await getApplicationCacheDirectory()).path}/chat_attachments';
        final dir = Directory(
          account == null ? root : '$root/${accountFolderName(account!)}',
        );
        await dir.create(recursive: true);
        return dir;
      }().catchError((Object error, StackTrace stack) {
        _dir = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<File?> _file(String name) async {
    if (!isAttachmentFileName(name)) return null;
    try {
      return File('${(await _folder).path}/$name');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> exists(String name) async =>
      (await (await _file(name))?.exists()) ?? false;

  @override
  Future<Uint8List?> open(String name) async {
    try {
      final file = await _file(name);
      return file == null || !await file.exists()
          ? null
          : await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// [path] resolved, under the app's temporary or cache folder and outside `chat_attachments/`
  /// (both sides resolved, compared with a trailing separator: audit 2 N4).
  Future<bool> _isPluginCopy(String path) async {
    try {
      final real = await File(path).resolveSymbolicLinks();
      final roots = [
        await (await getTemporaryDirectory()).resolveSymbolicLinks(),
        await (await getApplicationCacheDirectory()).resolveSymbolicLinks(),
      ];
      final ours = '${await (await _folder).resolveSymbolicLinks()}/';
      if (real.startsWith(ours)) return false;
      return roots.any((root) => real.startsWith('$root/'));
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> discardPicked(List<PickedAttachment> picked) async {
    for (final p in picked) {
      final path = p.path;
      if (path == null || !await _isPluginCopy(path)) continue;
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  @override
  Future<void> copyIn(String name, PickedAttachment picked) async {
    final target = await _file(name);
    if (target == null) return;
    if (picked.path case final path?) {
      await File(path).copy(target.path);
    } else if (picked.bytes case final bytes?) {
      await target.writeAsBytes(bytes);
    }
  }

  @override
  Future<Map<String, int>> list() async {
    final dir = await _folder;
    final out = <String, int>{};
    await for (final FileSystemEntity e in dir.list()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      out[name] = await e.length();
    }
    return out;
  }

  @override
  Future<void> remove(String name) async {
    try {
      await (await _file(name))?.delete();
    } catch (_) {}
  }
}

/// A folder name for an account ID: only letters, digits, `-` and `_` (an ID never names a path).
String accountFolderName(String account) =>
    'a-${account.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}';

/// The session stores of each profile, kept for the run (web, desktop and widget tests).
final _memoryAttachmentStoresProvider =
    Provider<Map<String?, MemoryAttachmentFileStore>>((ref) => {});

/// SPEC-AUTH-001 design.md §9.4: one profile's attachment store — an account's, or null for the device's own.
final attachmentStoreForProvider =
    Provider.family<AttachmentFileStore, String?>(
      (ref, account) => !kIsWeb && (Platform.isAndroid || Platform.isIOS)
          ? DeviceAttachmentFileStore(account: account)
          : ref
                .watch(_memoryAttachmentStoresProvider)
                .putIfAbsent(account, MemoryAttachmentFileStore.new),
    );

/// The device store on iOS and Android, the session store everywhere else (web, desktop, widget tests —
/// the host's real platform, not the test's target platform, decides). The shown profile's store.
final attachmentFileStoreProvider = Provider<AttachmentFileStore>(
  (ref) =>
      ref.watch(attachmentStoreForProvider(ref.watch(activeAccountProvider))),
);
