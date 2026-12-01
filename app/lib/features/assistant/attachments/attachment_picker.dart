import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../../../core/chat/attachment_files.dart';

// SPEC-CHAT-005 design.md §11.1: the only folder that imports the picker plugins. Tests use a fake port.

/// Which access a refusal was about (the sentence names it).
enum AttachmentSource { photos, camera, files }

/// What a pick returned.
@immutable
sealed class AttachmentPick {
  const AttachmentPick();
}

final class AttachmentPicked extends AttachmentPick {
  const AttachmentPicked(this.items);

  final List<PickedAttachment> items;
}

/// The OS refused access (design.md §10).
final class AttachmentDenied extends AttachmentPick {
  const AttachmentDenied(this.source);

  final AttachmentSource source;

  String get text => switch (source) {
    AttachmentSource.photos => '설정 앱에서 콜비의 사진 접근을 켜 주세요',
    AttachmentSource.camera => '설정 앱에서 콜비의 카메라 접근을 켜 주세요',
    AttachmentSource.files => '설정 앱에서 콜비의 파일 접근을 켜 주세요',
  };
}

final class AttachmentCancelled extends AttachmentPick {
  const AttachmentCancelled();
}

/// The picker port (design.md §11.1).
abstract class AttachmentPicker {
  /// Photos and videos from the library (images downscaled to 2048, quality 85).
  Future<AttachmentPick> pickMedia();

  /// One photo from the camera (never a video: the microphone sentence does not cover it, audit S10).
  Future<AttachmentPick> takePhoto();

  /// Files of any type.
  Future<AttachmentPick> pickFiles();

  /// The plugins' temporary copies (phones only); called once the file store is idle after a close.
  Future<void> clearTemporaryFiles();

  /// The camera row shows only where a camera can be used (not on the web).
  bool get canUseCamera;

  /// Assistant screens open now; a close cleans the plugins' copies only when none is left open (audit 3 N3).
  int openScreens = 0;
}

/// The plugin adapter. Where the plugins cannot work (desktop, test hosts) it never calls them.
class PlatformAttachmentPicker extends AttachmentPicker {
  static bool get _phone => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  static bool get _supported => kIsWeb || _phone;

  final _images = ImagePicker();

  @override
  bool get canUseCamera => _phone;

  static String _mimeOf(String name, String? mime) {
    if (mime != null && mime.isNotEmpty) return mime;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'heic' => 'image/heic',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };
  }

  Future<PickedAttachment> _fromXFile(XFile file) async {
    final mime = _mimeOf(file.name, file.mimeType);
    return PickedAttachment(
      kind: attachmentKindOf(mime: mime, name: file.name),
      name: file.name,
      size: await file.length(),
      mime: mime,
      bytes: kIsWeb ? await file.readAsBytes() : null,
      path: kIsWeb ? null : file.path,
    );
  }

  static bool _denied(PlatformException e) =>
      e.code.contains('access_denied') || e.code.contains('permission');

  @override
  Future<AttachmentPick> pickMedia() async {
    if (!_supported) return const AttachmentCancelled();
    try {
      final files = await _images.pickMultipleMedia(
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
      if (files.isEmpty) return const AttachmentCancelled();
      return AttachmentPicked([for (final f in files) await _fromXFile(f)]);
    } on PlatformException catch (e) {
      return _denied(e)
          ? const AttachmentDenied(AttachmentSource.photos)
          : const AttachmentCancelled();
    } catch (_) {
      return const AttachmentCancelled();
    }
  }

  @override
  Future<AttachmentPick> takePhoto() async {
    if (!_phone) return const AttachmentCancelled();
    try {
      final file = await _images.pickImage(
        source: ImageSource.camera,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
      if (file == null) return const AttachmentCancelled();
      return AttachmentPicked([await _fromXFile(file)]);
    } on PlatformException catch (e) {
      return _denied(e)
          ? const AttachmentDenied(AttachmentSource.camera)
          : const AttachmentCancelled();
    } catch (_) {
      return const AttachmentCancelled();
    }
  }

  @override
  Future<AttachmentPick> pickFiles() async {
    if (!_supported) return const AttachmentCancelled();
    try {
      // Android picks through the system document picker (no storage permission, manifest form A).
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return const AttachmentCancelled();
      return AttachmentPicked([
        for (final f in files)
          PickedAttachment(
            kind: attachmentKindOf(mime: null, name: f.name),
            name: f.name,
            size: f.lengthSync() ?? await f.length() ?? 0,
            mime: _mimeOf(f.name, null),
            bytes: kIsWeb ? await f.readAsBytes() : null,
            path: kIsWeb ? null : f.path,
          ),
      ]);
    } on PlatformException catch (e) {
      return _denied(e)
          ? const AttachmentDenied(AttachmentSource.files)
          : const AttachmentCancelled();
    } catch (_) {
      return const AttachmentCancelled();
    }
  }

  @override
  Future<void> clearTemporaryFiles() async {
    if (!_phone) return;
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (_) {}
  }
}

final attachmentPickerProvider = Provider<AttachmentPicker>(
  (ref) => PlatformAttachmentPicker(),
);
